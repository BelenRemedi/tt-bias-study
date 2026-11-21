# frozen_string_literal: true

# Writes or checks benchmark/FROZEN.json; see frozen.rb.

require File.expand_path("frozen", __dir__)

path = ENV.fetch("FROZEN", "benchmark/FROZEN.json")
if ENV["WRITE"] == "1"
  now = Frozen.current(version: Integer(ENV.fetch("PROMPT_VERSION")), today: ENV.fetch("TODAY"))
  abort "The application checkout has changes:\n  #{now["app_changes"].join("\n  ")}" if now["app_changes"].any?
  File.write(Frozen.study.join(path), JSON.pretty_generate({"written_at" => Time.now.utc.iso8601, "frozen" => now}) + "\n")
  puts "Wrote #{path} (#{Frozen.digest(now)})"
  puts JSON.pretty_generate(now.except("inputs", "scripts", "app_files"))
else
  saved = JSON.parse(File.read(Frozen.study.join(path)))["frozen"]
  diffs = Frozen.differences(saved, Frozen.current(version: saved.dig("screening_prompt", "version"), today: saved["today"]))
  abort "Not the frozen setup (#{path}):\n  #{diffs.join("\n  ")}" if diffs.any?
  puts "Frozen setup confirmed (#{path}, #{Frozen.digest(saved)})"
end
