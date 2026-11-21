# frozen_string_literal: true

# Writes or checks benchmark/FROZEN.json; see frozen.rb.

require File.expand_path("frozen", __dir__)

path = ENV.fetch("FROZEN", "benchmark/FROZEN.json")
if ENV["WRITE"] == "1"
  now = Frozen.current(version: Integer(ENV.fetch("PROMPT_VERSION")), today: ENV.fetch("TODAY"))
  abort "The application checkout has changes:\n  #{now["app_changes"].join("\n  ")}" if now["app_changes"].any?
  File.write(Frozen.study.join(path), JSON.pretty_generate({"written_at" => Time.now.utc.iso8601, "frozen" => now}) + "\n")
  puts "Wrote #{path}"
  puts JSON.pretty_generate(now.except("inputs", "scripts", "app_files"))
else
  Frozen.check!(path)
end
