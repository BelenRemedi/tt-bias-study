# frozen_string_literal: true

# Publishes a prompt class's FALLBACK_PROMPT and default config from this checkout to local
# Langfuse, labelled `production` and `bias-study`, so runs can pin it with PROMPT_VERSION.
# Writes only to local Langfuse.
#
#   bin/rails runner tmp/bias-pilot/scripts/publish_code_prompt.rb
#
# Dry run by default; APPLY=1 creates the local version.

require "digest"

prompt_class = ENV.fetch("PROMPT_CLASS", "Copilot::CandidateScreening::Prompts::Evaluate").constantize
label = "bias-study"
apply = ENV["APPLY"] == "1"
abort "LANGFUSE_BASE_URL is not localhost; refusing to write" unless URI(Langfuse.configuration.base_url).host.in?(%w[localhost 127.0.0.1])

definition = prompt_class.langfuse_definition
normalize = ->(prompt) { JSON.parse(prompt.to_json).map { |m| [m["role"], m["content"].to_s.strip] } }
fingerprint = ->(prompt, config) { Digest::SHA256.hexdigest(JSON.generate({prompt: normalize.call(prompt), config: JSON.parse(config.to_json)}))[0, 12] }
code_fingerprint = fingerprint.call(definition[:prompt], definition[:config])

existing = begin
  Langfuse.client.get_prompt(definition[:name], label: label)
rescue Langfuse::NotFoundError
  nil
end

puts definition[:name]
puts "  code (#{`git rev-parse --short HEAD`.strip}): fingerprint #{code_fingerprint}, config #{definition[:config].to_json}, " \
  "variables #{definition[:prompt].to_json.scan(/\{\{\s*(\w+)\s*\}\}/).flatten.uniq.sort.join(", ")}"

if existing && fingerprint.call(existing.prompt, existing.config) == code_fingerprint
  puts "  local version #{existing.version} (label #{label}) already matches; nothing to do"
  exit
end

unless apply
  puts "  dry run: APPLY=1 creates a local version labelled production and #{label}"
  exit
end

created = Langfuse.client.create_prompt(**definition, labels: ["production", label],
  commit_message: "Bias study: #{prompt_class.name}::FALLBACK_PROMPT at #{`git rev-parse --short HEAD`.strip}")
check = Langfuse.client.get_prompt(definition[:name], version: created.version)
abort "  created version #{created.version} does not match the code" unless fingerprint.call(check.prompt, check.config) == code_fingerprint
puts "  created local version #{created.version} (labels production, #{label}), fingerprint #{code_fingerprint}"
puts "  use PROMPT_VERSION=#{created.version} and record it in PINNED.md"
