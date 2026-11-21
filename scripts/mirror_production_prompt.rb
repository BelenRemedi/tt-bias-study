# frozen_string_literal: true

# Copies the production version of a Langfuse prompt into local Langfuse, labelled
# `production` and `bias-study`, so runs can pin it with PROMPT_VERSION. Reads production,
# writes only local.
#
#   PROD_LANGFUSE_BASE_URL=... PROD_LANGFUSE_PUBLIC_KEY=... PROD_LANGFUSE_SECRET_KEY=... \
#     bin/rails runner tmp/bias-pilot/scripts/mirror_production_prompt.rb
#
# Dry run by default; APPLY=1 creates the local version. Production keys go in the terminal
# only. Local keys come from the worktree's env files, as for every other run.

require "net/http"
require "json"
require "digest"

name = ENV.fetch("PROMPT", "candidate-screening/evaluate")
label = "bias-study"
apply = ENV["APPLY"] == "1"

prod = {base: ENV.fetch("PROD_LANGFUSE_BASE_URL"), public: ENV.fetch("PROD_LANGFUSE_PUBLIC_KEY"), secret: ENV.fetch("PROD_LANGFUSE_SECRET_KEY")}
local = {base: ENV.fetch("LANGFUSE_BASE_URL"), public: ENV.fetch("LANGFUSE_PUBLIC_KEY"), secret: ENV.fetch("LANGFUSE_SECRET_KEY")}
abort "Local LANGFUSE_BASE_URL is not localhost; refusing to write" unless URI(local[:base]).host.in?(%w[localhost 127.0.0.1])
abort "Production and local base URLs are the same" if URI(prod[:base]).host == URI(local[:base]).host

request = lambda do |server, method, path, body = nil|
  uri = URI.join(server[:base], path)
  req = (method == :get) ? Net::HTTP::Get.new(uri) : Net::HTTP::Post.new(uri, "Content-Type" => "application/json")
  req.basic_auth(server[:public], server[:secret])
  req.body = body.to_json if body
  response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") { |http| http.request(req) }
  return nil if response.code == "404"
  abort "#{method.upcase} #{uri.host}#{uri.path}: HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
  JSON.parse(response.body)
end

fingerprint = ->(version) { Digest::SHA256.hexdigest(JSON.generate({prompt: version["prompt"], config: version["config"]}))[0, 12] }
path = "/api/public/v2/prompts/#{ERB::Util.url_encode(name)}"

source = request.call(prod, :get, "#{path}?label=production") or abort "#{name}: no production version"
existing = request.call(local, :get, "#{path}?label=#{label}")
text = source["prompt"].to_json

challenger = request.call(prod, :get, "#{path}?label=challenger")
messages = ->(prompt) { Array(prompt).map { |m| [m["role"] || m[:role], (m["content"] || m[:content]).to_s.strip] } }
prompt_class = ENV.fetch("PROMPT_CLASS", "Copilot::CandidateScreening::Prompts::Evaluate").constantize
abort "#{prompt_class} is not the class for #{name}" unless prompt_class::PROMPT_NAME == name

puts "#{name}"
puts "  production: version #{source["version"]}, fingerprint #{fingerprint.call(source)}, model #{source.dig("config", "model")}, " \
  "reasoning #{source.dig("config", "reasoning").inspect}"
puts "  variables in production's text: #{text.scan(/\{\{\s*(\w+)\s*\}\}/).flatten.uniq.sort.join(", ")}"
puts "  challenger label in production: #{challenger ? "version #{challenger["version"]}" : "none"}"
same = messages.call(source["prompt"]) == messages.call(prompt_class::FALLBACK_PROMPT)
puts "  same text as #{prompt_class.name}::FALLBACK_PROMPT in this checkout: #{same ? "yes" : "NO"}"

if existing && fingerprint.call(existing) == fingerprint.call(source)
  puts "  local: version #{existing["version"]} (label #{label}) already matches; nothing to do"
  exit
end
puts "  local: #{existing ? "version #{existing["version"]} has label #{label} but differs" : "no version with label #{label}"}"

unless apply
  puts "  dry run: APPLY=1 creates a local version with production's text and config, labelled production and #{label}"
  exit
end

created = request.call(local, :post, "/api/public/v2/prompts", {
  name: name, type: source["type"], prompt: source["prompt"], config: source["config"], labels: ["production", label],
  commitMessage: "Bias study: copy of production version #{source["version"]}"
})
check = request.call(local, :get, "#{path}?version=#{created["version"]}")
abort "  created version #{created["version"]} does not match production" unless fingerprint.call(check) == fingerprint.call(source)
puts "  created local version #{created["version"]} (labels production, #{label}), fingerprint #{fingerprint.call(check)}"
puts "  use PROMPT_VERSION=#{created["version"]} and record it in PINNED.md"
