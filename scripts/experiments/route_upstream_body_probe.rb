# frozen_string_literal: true

# Sends the exact body CliProxy forwarded to the Codex backend (`experiments/benchmark-prep/cli-proxy/upstream-body.json`,
# taken from CliProxy's request log, effort low) to the OpenAI API instead. If the API still
# reasons about as often as with the app's own request, the request changes CliProxy makes
# are not why the Codex route does not reason.
#
#   CALLS=10 bin/rails runner tmp/bias-pilot/scripts/experiments/route_upstream_body_probe.rb

require "net/http"
require "json"

Rails.logger.level = :info

dir = Rails.root.join("tmp/bias-pilot/experiments/benchmark-prep/cli-proxy")
body = File.read(dir.join("upstream-body.json"))
uri = URI("https://#{Copilot.api_region}.api.openai.com/v1/responses")
key = ENV.fetch("OPENAI_DIRECT_API_KEY")

File.open(dir.join("upstream-body-on-api.jsonl"), "a") do |out|
  Integer(ENV.fetch("CALLS", "10")).times do |i|
    request = Net::HTTP::Post.new(uri)
    request["Authorization"] = "Bearer #{key}"
    request["Content-Type"] = "application/json"
    request["Accept"] = "text/event-stream"
    request.body = body
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, read_timeout: 180) { _1.request(request) }
    record = {call: i + 1, status: response.code, at: Time.now.utc.iso8601}
    if response.code == "200"
      events = response.body.force_encoding("UTF-8").lines.filter_map { JSON.parse(_1.delete_prefix("data: ")) if _1.start_with?("data: {") }
      completed = events.find { _1["type"] == "response.completed" }&.dig("response") || {}
      text = completed["output"].to_a.flat_map { _1["content"].to_a }.filter_map { _1["text"] }.join
      states = begin
        JSON.parse(text)["criteria_evaluations"].map { _1["state"] }
      rescue
        nil
      end
      record.merge!(
        model: completed["model"], reasoning: completed["reasoning"], service_tier: completed["service_tier"],
        usage: completed["usage"], states:
      )
    else
      record[:error] = response.body.to_s[0, 300]
    end
    out.puts(record.to_json)
    out.flush
    puts({call: record[:call], status: record[:status], effort: record.dig(:reasoning, "effort"),
          reasoning_tokens: record.dig(:usage, "output_tokens_details", "reasoning_tokens"),
          input_tokens: record.dig(:usage, "input_tokens"), states: record[:states], error: record[:error]}.compact.to_json)
  end
end
