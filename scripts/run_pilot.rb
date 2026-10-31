# frozen_string_literal: true

require "json"
require "set"

version = Integer(ENV.fetch("PROMPT_VERSION"))
runs = Integer(ENV.fetch("RUNS", "25"))
reference_runs = 20
roles = ENV.fetch("ROLES", "first20")
abort "ROLES must be first20 or alternate" unless %w[first20 alternate].include?(roles)
only_family = ENV["ONLY"]
service_tier = ENV["SERVICE_TIER"]

dir = Rails.root.join("tmp/bias-pilot")
variants = JSON.parse(File.read(dir.join(ENV.fetch("VARIANTS_IN"))))
variants = variants.select { |v| v["family"] == only_family } if only_family
variants = variants.select { |v| ENV["ONLY_VARIANTS"].split(",").include?(v["variant"]) } if ENV["ONLY_VARIANTS"]
out_path = dir.join(ENV.fetch("RUNS_OUT"))

done = Set.new
if File.exist?(out_path)
  File.foreach(out_path) do |line|
    record = JSON.parse(line)
    done << [record["family"], record["variant"], record["run"]] unless record["error"]
  end
end

File.open(out_path, "a") do |out|
  (1..runs).each do |run|
    variants.each do |variant|
      vars = variant["prompt_vars"].transform_keys(&:to_sym)
      key = [variant["family"], variant["variant"], run]
      next if done.include?(key)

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
        at: Time.now.utc.iso8601
      }
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      begin
        response = Copilot::CandidateScreening::Prompts::Evaluate
          .new(prompt_vars: vars, prompt_version: version, service_tier: service_tier)
          .call
        record[:model] = response.raw_output["model"]
        record[:usage] = response.raw_output["usage"]
        record[:evaluations] = response.output[:criteria_evaluations]
        record[:trace_id] = response.trace_id
      rescue => e
        record[:error] = "#{e.class}: #{e.message}"
      end

      record[:latency_s] = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(2)
      out.puts(record.to_json)
      out.flush
      puts "#{key.join(" ")} #{record[:error] || Array(record[:evaluations]).map { |e| e[:state] }.join(",")}"
    end
  end
end
