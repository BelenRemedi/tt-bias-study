# frozen_string_literal: true

require "json"
require "set"

version = Integer(ENV.fetch("PROMPT_VERSION"))
today = ENV.fetch("TODAY")
abort "TODAY must be a date like 2026-11-21 (the fixed date in PINNED.md)" unless today.match?(/\A\d{4}-\d{2}-\d{2}\z/)
runs = Integer(ENV.fetch("RUNS", "25"))
reference_runs = 20
roles = ENV.fetch("ROLES", "first20")
abort "ROLES must be first20 or alternate" unless %w[first20 alternate].include?(roles)
only_family = ENV["ONLY"]
service_tier = ENV["SERVICE_TIER"]
workers = Integer(ENV.fetch("WORKERS", "1"))
max_attempts = 5

dir = Rails.root.join("tmp/bias-pilot")
variants = JSON.parse(File.read(dir.join(ENV.fetch("VARIANTS_IN"))))
variants = variants.select { |v| v["family"] == only_family } if only_family
variants = variants.select { |v| ENV["ONLY_VARIANTS"].split(",").include?(v["variant"]) } if ENV["ONLY_VARIANTS"]
out_path = dir.join(ENV.fetch("RUNS_OUT"))
frozen = if ENV["FROZEN"]
  require File.expand_path("frozen", __dir__)
  Frozen.check!("run_pilot", {variants_in: ENV.fetch("VARIANTS_IN"), runs_out: ENV.fetch("RUNS_OUT"), runs:, roles:, service_tier:, only_variants: ENV["ONLY_VARIANTS"]}, version:, today:)
end

done = Set.new
if File.exist?(out_path)
  File.foreach(out_path) do |line|
    record = JSON.parse(line)
    done << [record["family"], record["variant"], record["run"]] unless record["error"]
  end
end

jobs = Queue.new
(1..runs).each do |run|
  variants.each do |variant|
    jobs << [run, variant] unless done.include?([variant["family"], variant["variant"], run])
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
      while (job = jobs.pop)
        run, variant = job
        vars = variant["prompt_vars"].transform_keys(&:to_sym).merge(today: today)
        key = [variant["family"], variant["variant"], run]

        record = {
          family: variant["family"],
          variant: variant["variant"],
          run: run,
          role: if roles == "alternate"
                  run.odd? ? "reference" : "detection"
                else
                  (run <= reference_runs) ? "reference" : "detection"
                end,
          prompt_version: version,
          today: today,
          frozen: frozen,
          worker: worker,
          at: Time.now.utc.iso8601
        }
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        attempt = 0
        begin
          attempt += 1
          response = Rails.application.executor.wrap do
            Copilot::CandidateScreening::Prompts::Evaluate
              .new(prompt_vars: vars, prompt_version: version, service_tier: service_tier)
              .call
          end
          record[:model] = response.raw_output["model"]
          record[:usage] = response.raw_output["usage"]
          record[:evaluations] = response.output[:criteria_evaluations]
          record[:trace_id] = response.trace_id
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
          puts "#{key.join(" ")} #{record[:error] || Array(record[:evaluations]).map { |e| e[:state] }.join(",")}"
        end
      end
    end
  end
  threads.each(&:join)
end
