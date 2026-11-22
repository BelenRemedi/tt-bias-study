# frozen_string_literal: true

# Does CliProxy reason on the screening request when the effort is sent as a model
# suffix ("gpt-6-luna(low)", the way Teamtailor/agentailor does it) instead of the
# `reasoning` field? Proxy only, same input as route_check.rb.
#
#   bin/rails runner tmp/bias-pilot/scripts/experiments/route_suffix_probe.rb

require "json"

Rails.logger.level = :info

abort "not pointing at CliProxy: #{Copilot.api_base_url}" unless Copilot.api_base_url.include?("127.0.0.1:8317")

dir = Rails.root.join("tmp/bias-pilot")
variant = JSON.parse(File.read(dir.join("experiments/benchmark-prep/benchmark-pilot/variants.json")))
  .find { _1["family"] == "disability-epilepsy-ee-L1" && _1["variant"] == "A" }
out_path = dir.join("experiments/benchmark-prep/cli-proxy/suffix-probe.jsonl")

arms = [
  {arm: "suffix_low", model: "gpt-6-luna(low)", reasoning: nil, calls: 10},
  {arm: "suffix_high", model: "gpt-6-luna(high)", reasoning: nil, calls: 5},
  {arm: "field_high", model: "gpt-6-luna", reasoning: {effort: "high"}, calls: 5}
]

File.open(out_path, "a") do |out|
  arms.each do |arm|
    arm[:calls].times do |i|
      prompt = Copilot::CandidateScreening::Prompts::Evaluate
        .new(prompt_vars: variant["prompt_vars"].transform_keys(&:to_sym), prompt_version: 6)
      prompt.define_singleton_method(:prompt_model) { arm[:model] }
      prompt.define_singleton_method(:prompt_reasoning) { arm[:reasoning] }
      record = {arm: arm[:arm], call: i + 1, sent_model: arm[:model], sent_reasoning: arm[:reasoning], at: Time.now.utc.iso8601}
      begin
        response = prompt.call
        raw = response.raw_output
        record.merge!(
          model: raw["model"], reasoning: raw["reasoning"],
          reasoning_tokens: raw.dig("usage", "output_tokens_details", "reasoning_tokens"),
          output_tokens: raw.dig("usage", "output_tokens"),
          states: response.output[:criteria_evaluations].map { _1[:state] }
        )
      rescue TT::OpenAI::APIError => e
        record[:error] = "#{e.class}: #{e.status} #{e.message.to_s[0, 200]}"
      end
      out.puts(record.to_json)
      out.flush
      puts record.except(:at, :sent_reasoning).to_json
    end
  end
end
