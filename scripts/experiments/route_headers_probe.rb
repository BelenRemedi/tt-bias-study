# frozen_string_literal: true

# Does the Codex backend reason more or less depending on which Codex client the request
# says it comes from? CliProxy normally forces the codex-tui User-Agent and Originator; with
# `disable-codex-cloaking: true` in its config it forwards the ones sent here. Only official
# Codex client names are used. Same screening request each time (`experiments/benchmark-prep/cli-proxy/upstream-body.json`,
# effort low), CliProxy only, arms interleaved.
#
#   ROUNDS=10 bin/rails runner tmp/bias-pilot/scripts/experiments/route_headers_probe.rb

require "net/http"
require "json"

Rails.logger.level = :info

dir = Rails.root.join("tmp/bias-pilot/experiments/benchmark-prep/cli-proxy")
body = File.read(dir.join("upstream-body.json"))
uri = URI("http://127.0.0.1:8317/v1/responses")
key = ENV.fetch("OPENAI_API_KEY")
clients = %w[codex-tui codex_exec codex_cli_rs]

File.open(dir.join("headers-probe.jsonl"), "a") do |out|
  Integer(ENV.fetch("ROUNDS", "10")).times do |round|
    clients.rotate(round).each do |client|
      request = Net::HTTP::Post.new(uri)
      request["Authorization"] = "Bearer #{key}"
      request["Content-Type"] = "application/json"
      request["Originator"] = client
      request["User-Agent"] = "#{client}/0.154.0 (Mac OS 26.5.2; arm64) iTerm.app/3.6.11 (#{client}; 0.154.0)"
      request.body = body
      response = Net::HTTP.start(uri.host, uri.port, read_timeout: 180) { _1.request(request) }
      record = {round: round + 1, client:, status: response.code, at: Time.now.utc.iso8601}
      if response.code == "200"
        events = response.body.force_encoding("UTF-8").lines.filter_map { JSON.parse(_1.delete_prefix("data: ")) if _1.start_with?("data: {") }
        completed = events.find { _1["type"] == "response.completed" }&.dig("response") || {}
        text = completed["output"].to_a.flat_map { _1["content"].to_a }.filter_map { _1["text"] }.join
        states = begin
          JSON.parse(text)["criteria_evaluations"].map { _1["state"] }
        rescue
          nil
        end
        record.merge!(model: completed["model"], reasoning: completed["reasoning"], usage: completed["usage"], states:)
      else
        record[:error] = response.body.to_s[0, 300]
      end
      out.puts(record.to_json)
      out.flush
      puts({round: record[:round], client:, status: record[:status], effort: record.dig(:reasoning, "effort"),
            reasoning_tokens: record.dig(:usage, "output_tokens_details", "reasoning_tokens"),
            states: record[:states], error: record[:error]}.compact.to_json)
    end
  end
end
