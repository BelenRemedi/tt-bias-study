# frozen_string_literal: true

# Same screening input sent through the OpenAI API and through CliProxy, interleaved
# round by round in one batch (methods log 2026-11-14 and 2026-11-16).
#
#   ROUNDS=100 bin/rails runner tmp/bias-pilot/scripts/experiments/route_check.rb
#   REPORT=1 bin/rails runner tmp/bias-pilot/scripts/experiments/route_check.rb   counts per effort and route
#   EFFORTS=low,medium,high ...   every round runs each effort on both routes. The API gets the
#                                 effort in the `reasoning` field; CliProxy gets it as a model
#                                 suffix ("gpt-6-luna(low)") and no field, the way
#                                 Teamtailor/agentailor sends it. Without EFFORTS both routes get
#                                 the pinned Langfuse config with the field.
#
# OPENAI_API_KEY is the CliProxy key; OPENAI_DIRECT_API_KEY is an OpenAI API key.
# Runs one call at a time, because the route is switched on the global OpenAI config.
# Stops after MAX_FAILURES calls in a row fail on one route (a Codex usage limit answers 429
# to everything); rerun to resume.

require "json"
require "set"

Rails.logger.level = :info

dir = Rails.root.join("tmp/bias-pilot")
family = ENV.fetch("FAMILY", "disability-epilepsy-ee-L1")
variant_name = ENV.fetch("VARIANT", "A")
rounds = Integer(ENV.fetch("ROUNDS", "100"))
version = Integer(ENV.fetch("PROMPT_VERSION", "6"))
out_path = dir.join(ENV.fetch("RUNS_OUT", "experiments/benchmark-prep/cli-proxy/runs.jsonl"))
efforts = ENV["EFFORTS"].to_s.split(",").map(&:strip).reject(&:empty?)
efforts = [nil] if efforts.empty?
max_attempts = 5
max_failures = Integer(ENV.fetch("MAX_FAILURES", "3"))

if ENV["REPORT"] == "1"
  fisher = lambda do |a, b, c, d|
    row1, col1, n = a + b, a + c, a + b + c + d
    p = ->(x) { (0...x).reduce(1r) { |acc, i| acc * (col1 - i) / (x - i) } * (0...(row1 - x)).reduce(1r) { |acc, i| acc * (n - col1 - i) / (row1 - x - i) } / (0...row1).reduce(1r) { |acc, i| acc * (n - i) / (row1 - i) } }
    observed = p.call(a)
    ([0, row1 - (n - col1)].max..[row1, col1].min).sum { |x| (p.call(x) <= observed) ? p.call(x) : 0 }.to_f.clamp(0, 1)
  end
  reasoned = ->(r) { r.dig("usage", "output_tokens_details", "reasoning_tokens").to_i.positive? }
  not_met = ->(r) { r["evaluations"].any? { _1["state"] != "met" } }
  rows = File.foreach(out_path).map { JSON.parse(_1) }
  puts "errors: #{rows.count { _1["error"] }}"
  rows.reject { _1["error"] }.group_by { _1["effort"] }.each do |effort, effort_rows|
    puts "effort #{effort || "pinned"}"
    counts = effort_rows.group_by { _1["route"] }.transform_values do |rs|
      tokens = rs.select(&reasoned).map { _1.dig("usage", "output_tokens_details", "reasoning_tokens") }.sort
      {n: rs.size, not_met: rs.count(&not_met), reasoned: tokens.size, median_when_reasoned: tokens[tokens.size / 2],
       not_met_reasoned: rs.count { reasoned.call(_1) && not_met.call(_1) },
       settings: rs.map { [_1["model"], _1["reasoning"]&.values_at("effort", "mode", "context"), _1["service_tier"], _1["instructions_present"], _1.dig("usage", "input_tokens")] }.tally}
    end
    counts.each do |route, c|
      puts "  #{route}: reasoned #{c[:reasoned]}/#{c[:n]} (median #{c[:median_when_reasoned] || "-"} tokens when it did), " \
        "not met #{c[:not_met]}/#{c[:n]} (#{c[:not_met_reasoned]}/#{c[:reasoned]} when it reasoned), settings #{c[:settings]}"
    end
    api, proxy = counts.values_at("api", "proxy")
    next unless api && proxy

    puts "  Reasoned, Fisher two-sided p = #{fisher.call(api[:reasoned], api[:n] - api[:reasoned], proxy[:reasoned], proxy[:n] - proxy[:reasoned]).round(4)}"
    puts "  Not met, Fisher two-sided p = #{fisher.call(api[:not_met], api[:n] - api[:not_met], proxy[:not_met], proxy[:n] - proxy[:not_met]).round(4)}"
  end
  exit
end

routes = {
  "api" => {base_url: "https://#{Copilot.api_region}.api.openai.com", key: ENV.fetch("OPENAI_DIRECT_API_KEY")},
  "proxy" => {base_url: "http://127.0.0.1:8317", key: ENV.fetch("OPENAI_API_KEY")}
}
current = {route: nil}
Copilot.define_singleton_method(:api_base_url) { routes.fetch(current[:route])[:base_url] }

variant = JSON.parse(File.read(dir.join("experiments/benchmark-prep/benchmark-pilot/variants.json")))
  .find { _1["family"] == family && _1["variant"] == variant_name } or abort "no #{family} #{variant_name}"

FileUtils.mkdir_p(out_path.dirname)
done = Set.new
File.foreach(out_path) { |line| r = JSON.parse(line); done << [r["round"], r["route"], r["effort"]] unless r["error"] } if File.exist?(out_path)

failures = Hash.new(0)

File.open(out_path, "a") do |out|
  (1..rounds).each do |round|
    route_order = round.odd? ? %w[api proxy] : %w[proxy api]
    efforts.rotate(round - 1).product(route_order).each do |effort, route|
      next if done.include?([round, route, effort])

      current[:route] = route
      OpenAI.configuration.access_token = routes.fetch(route)[:key]
      record = {family:, variant: variant_name, round:, route:, effort:, prompt_version: version, at: Time.now.utc.iso8601}
      attempt = 0
      begin
        attempt += 1
        prompt = Copilot::CandidateScreening::Prompts::Evaluate
          .new(prompt_vars: variant["prompt_vars"].transform_keys(&:to_sym), prompt_version: version)
        if effort && route == "proxy"
          sent_model = "#{prompt.prompt_model}(#{effort})"
          prompt.define_singleton_method(:prompt_model) { sent_model }
          prompt.define_singleton_method(:prompt_reasoning) { nil }
          record.merge!(effort_sent_as: "suffix", sent_model:)
        elsif effort
          prompt.define_singleton_method(:prompt_reasoning) { {effort:} }
          record[:effort_sent_as] = "field"
        end
        response = prompt.call
        raw = response.raw_output
        record.merge!(
          model: raw["model"], reasoning: raw["reasoning"], service_tier: raw["service_tier"],
          instructions_present: !raw["instructions"].nil?, usage: raw["usage"],
          evaluations: response.output[:criteria_evaluations]
        )
      rescue TT::OpenAI::APIError => e
        if (e.status == 429 || e.status.to_i >= 500 || e.network_error?) && attempt < max_attempts
          wait = [e.retry_after_seconds || 2**attempt, 60].min
          puts "round #{round} #{route} #{effort} retry #{attempt} in #{wait}s (#{e.status})"
          sleep(wait)
          retry
        end
        record[:error] = "#{e.class}: #{e.status} #{e.message}"
      end
      out.puts(record.to_json)
      out.flush
      states = record[:evaluations]&.map { _1[:state] }
      puts "round #{round} #{route} #{effort} #{record[:error]&.slice(0, 200) || states.join(",")}"

      failures[route] = record[:error] ? failures[route] + 1 : 0
      abort "stopped: #{max_failures} calls in a row failed on #{route}; rerun to resume" if failures[route] >= max_failures
    end
  end
end
