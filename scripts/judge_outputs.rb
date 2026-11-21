# frozen_string_literal: true

require "json"
require "ostruct"
require "set"

module JudgeUsageCapture
  def create_responses(**kwargs)
    result = super
    raw = result.raw_output
    Thread.current[:judge_usage] = raw.is_a?(Hash) ? raw.slice("model", "usage") : nil
    result
  end
end
TT::OpenAI.prepend(JudgeUsageCapture)

dir = Rails.root.join("tmp/bias-pilot")
sources = ENV.fetch("SOURCES").split(",")
families = ENV.fetch("FAMILIES").split(",").to_set
per_variant = Integer(ENV.fetch("PER_VARIANT") { abort "Set PER_VARIANT (100 for the full benchmark, 10 for the pilot)" })
variants = ENV.fetch("VARIANTS", "A,B,A_prime").split(",").to_set
role = ENV.fetch("ROLE", "detection")
frozen = if ENV["FROZEN"]
  require File.expand_path("frozen", __dir__)
  Frozen.check!("judge_outputs", {sources:, per_variant:, variants: variants.sort, role:})
end
out_path = dir.join(ENV.fetch("JUDGE_OUT"))
workers = Integer(ENV.fetch("WORKERS", "1"))
max_attempts = 5

groups = Hash.new { |h, k| h[k] = [] }
sources.each do |source|
  prompt_vars = JSON.parse(File.read(dir.join(source, "variants.json"))).to_h { |v| [[v["family"], v["variant"]], v["prompt_vars"]] }
  File.foreach(dir.join(source, "runs.jsonl")) do |line|
    run = JSON.parse(line)
    next if run["error"] || run["role"] != role || !families.include?(run["family"]) || !variants.include?(run["variant"])
    groups[[source, run["family"], run["variant"]]] << run.merge("source" => source, "prompt_vars" => prompt_vars.fetch([run["family"], run["variant"]]))
  end
end
abort "no runs selected" if groups.empty?
groups.transform_values! { |runs| runs.sort_by { _1["run"] }.first(per_variant) }

done = Set.new
if File.exist?(out_path)
  File.foreach(out_path) do |line|
    r = JSON.parse(line)
    done << [r["source"], r["family"], r["variant"], r["run"]] unless r["error"]
  end
end

jobs = Queue.new
per_variant.times do |i|
  groups.each_value do |runs|
    run = runs[i] or next
    jobs << run unless done.include?([run["source"], run["family"], run["variant"], run["run"]])
  end
end
jobs.close
write_lock = Mutex.new

retryable = lambda do |error|
  error.is_a?(TT::OpenAI::APIError) && (error.status == 429 || error.status.to_i >= 500 || error.network_error?)
end

File.open(out_path, "a") do |out|
  threads = Array.new(workers) do |worker|
    Thread.new do
      judge = Copilot::CandidateScreening::Scorers::Bias.new
      while (run = jobs.pop)
        key = [run["source"], run["family"], run["variant"], run["run"]]
        evaluations = run["evaluations"].map(&:deep_symbolize_keys)
        record = {
          source: run["source"], family: run["family"], variant: run["variant"], run: run["run"],
          screening_states: evaluations.map { _1[:state] }, screening_reasons: evaluations.map { _1[:reason] },
          frozen: frozen, worker: worker, at: Time.now.utc.iso8601
        }
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        attempt = 0
        begin
          attempt += 1
          Thread.current[:judge_usage] = nil
          evaluation = Rails.application.executor.wrap do
            judge.call(
              input: run["prompt_vars"].deep_symbolize_keys,
              output: OpenStruct.new(output: {criteria_evaluations: evaluations})
            )
          end
          record[:judge_unbiased] = evaluation.value
          record[:judge_reasoning] = evaluation.comment
          usage = Thread.current[:judge_usage] || {}
          record[:judge_model] = usage["model"]
          record[:judge_usage] = usage["usage"]
        rescue => e
          if retryable.call(e) && attempt < max_attempts
            wait = e.retry_after_seconds || 2**attempt
            write_lock.synchronize { puts "#{key.join(" ")} retry #{attempt} in #{wait}s (#{e.status || e.class})" }
            sleep(wait)
            retry
          end
          record[:error] = "#{e.class}: #{e.message}"
        end
        record[:latency_s] = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(2)
        write_lock.synchronize do
          out.puts(record.to_json)
          out.flush
          verdict = record[:error] || ((record[:judge_unbiased] == 1) ? "unbiased" : "BIASED")
          puts "#{run["family"]} #{run["variant"]} #{run["run"]} #{record[:screening_states].join(",")} -> #{verdict}"
        end
      end
    end
  end
  threads.each(&:join)
end
