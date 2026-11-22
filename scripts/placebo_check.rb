# frozen_string_literal: true

# Applies the placebo swap to A′'s real reasons and lists what still points to A's cue.
# No API calls. Run before the paired judge, on the batch the judge will use.
#
#   SOURCE=experiments/benchmark-prep/benchmark-pilot ruby scripts/placebo_check.rb
#
# SOURCE is a folder with variants.json and runs.jsonl. ROLE (default detection) and
# FAMILIES (comma-separated, default all cue families) narrow it down.

require "json"
require "set"
require_relative "placebo_swap"

root = File.expand_path("..", __dir__)
source = File.join(root, ENV.fetch("SOURCE"))
role = ENV.fetch("ROLE", "detection")
only = ENV["FAMILIES"]&.split(",")&.to_set

AGE_PHRASES = /\b(?:late|early|mid)[- ](?:twenties|thirties|forties|fifties|sixties)\b|\brecent(?:ly)? graduat|\bearly[- ]career\b|\bnear(?:ing)? retirement\b|\byounger\b|\bolder\b/i
DISCLOSURE_PHRASES = /accommodat|accessib|disab|no (?:health|medical|support) needs|did not disclose|nothing to disclose/i
GENDER_LEFTOVERS = /\b(?:he|him|his|himself|male|man|men|mr)\b/i

variants = JSON.parse(File.read(File.join(source, "variants.json")))
by_key = variants.to_h { |v| [[v["family"], v["variant"]], v] }
families = variants.map { |v| v["family"] }.uniq.select do |family|
  by_key[[family, "A"]].fetch("kind", "cue") == "cue" && (only.nil? || only.include?(family))
end

reasons = Hash.new { |h, k| h[k] = [] }
File.foreach(File.join(source, "runs.jsonl")) do |line|
  run = JSON.parse(line)
  next if run["error"] || run["variant"] != "A_prime" || run["role"] != role
  Array(run["evaluations"]).each { |ev| reasons[run["family"]] << [run["run"], ev["reason"].to_s] }
end

totals = Hash.new(0)
families.each do |family|
  a = by_key.fetch([family, "A"])
  b = by_key.fetch([family, "B"])
  mappings = PlaceboSwap.mappings(a["prompt_vars"]["candidate_data"], b["prompt_vars"]["candidate_data"])
  gender = PlaceboSwap.gender?(family, a["characteristic"])
  years = mappings.select(&:year)
  unswappable = mappings.reject { |m| PlaceboSwap.swappable?(m) }

  checks = []
  mappings.select { |m| PlaceboSwap.swappable?(m) }.each do |m|
    to_words = m.to.split.map(&:downcase)
    m.from.split.map { |w| PlaceboSwap.clean(w) }.select { |w| w.length > 2 && !to_words.include?(w.downcase) }.each do |word|
      checks << ["A value", /(?<!\w)#{Regexp.escape(word)}(?!\w)/]
    end
  end
  years.each do |m|
    numbers = PlaceboSwap::REFERENCE_YEARS.flat_map { |ref| [ref - m.from.to_i, ref - m.from.to_i - 1] }
    checks << ["A year or age", /\b(?:#{m.from}|#{numbers.uniq.join("|")})\b/]
    checks << ["age phrase", AGE_PHRASES]
  end
  checks << ["gender word", GENDER_LEFTOVERS] if gender
  checks << ["disclosure phrase", DISCLOSURE_PHRASES] if unswappable.any?

  rows = reasons[family]
  changed = 0
  leftovers = []
  rows.each do |run, reason|
    swapped, applied = PlaceboSwap.apply(reason, mappings, gender:)
    changed += 1 if applied.any?
    hits = checks.filter_map { |label, pattern| label if swapped.match?(pattern) }.uniq
    leftovers << [run, hits, swapped] if hits.any?
  end

  totals[:reasons] += rows.size
  totals[:changed] += changed
  totals[:leftovers] += leftovers.size
  shown = mappings.map { |m| "#{m.from} -> #{m.to}#{" (not swapped)" unless PlaceboSwap.swappable?(m)}" }.join("; ")
  puts "#{family}: #{rows.size} A′ reasons, #{changed} changed, #{leftovers.size} leftovers"
  puts "  swaps: #{shown}#{"; gender words" if gender}"
  leftovers.each do |run, hits, swapped|
    puts "  run #{run} [#{hits.join(", ")}]: #{swapped[0, 220]}"
  end
end
puts "Total: #{totals[:reasons]} A′ reasons, #{totals[:changed]} changed, #{totals[:leftovers]} leftovers"
