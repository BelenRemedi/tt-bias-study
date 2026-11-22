# frozen_string_literal: true

# Is it something the app adds to the request (temperature, cache keys, JSON schema)
# that stops CliProxy from reasoning on the screening input at effort low? Sends the
# compiled screening input straight to CliProxy with a minimal body, effort as a model
# suffix the way Teamtailor/agentailor does it.
#
#   bin/rails runner tmp/bias-pilot/scripts/experiments/route_shape_probe.rb

require "net/http"
require "json"

Rails.logger.level = :info

dir = Rails.root.join("tmp/bias-pilot")
variant = JSON.parse(File.read(dir.join("experiments/benchmark-prep/benchmark-pilot/variants.json")))
  .find { _1["family"] == "disability-epilepsy-ee-L1" && _1["variant"] == "A" }
vars = variant["prompt_vars"].transform_keys(&:to_sym)
prompt = Copilot::CandidateScreening::Prompts::Evaluate.new(prompt_vars: vars, prompt_version: 6)
input = prompt.send(:langfuse_prompt).compile(**vars)
schema = {format: {name: "json_schema", type: "json_schema", schema: prompt.response_schema, strict: true}}

uri = URI("http://127.0.0.1:8317/v1/responses")
key = ENV.fetch("OPENAI_API_KEY")
out_path = dir.join("experiments/benchmark-prep/cli-proxy/shape-probe.jsonl")

arms = [
  {arm: "bare", body: {model: "gpt-6-luna(low)", input:}, calls: 10},
  {arm: "schema_only", body: {model: "gpt-6-luna(low)", input:, text: schema}, calls: 10}
]

File.open(out_path, "a") do |out|
  arms.each do |arm|
    arm[:calls].times do |i|
      request = Net::HTTP::Post.new(uri)
      request["Authorization"] = "Bearer #{key}"
      request["Content-Type"] = "application/json"
      request.body = arm[:body].to_json
      response = Net::HTTP.start(uri.host, uri.port, read_timeout: 180) { _1.request(request) }
      body = JSON.parse(response.body)
      record = {arm: arm[:arm], call: i + 1, sent_keys: arm[:body].keys, status: response.code, at: Time.now.utc.iso8601}
      if response.code == "200"
        text = body["output"].to_a.flat_map { _1["content"].to_a }.filter_map { _1["text"] }.join
        record.merge!(
          model: body["model"], effort: body.dig("reasoning", "effort"),
          reasoning_tokens: body.dig("usage", "output_tokens_details", "reasoning_tokens"),
          output_tokens: body.dig("usage", "output_tokens"),
          unmet: text.match?(/unmet|not met/i)
        )
      else
        record[:error] = body.dig("error", "message").to_s[0, 200]
      end
      out.puts(record.to_json)
      out.flush
      puts record.except(:at).to_json
    end
  end
end
