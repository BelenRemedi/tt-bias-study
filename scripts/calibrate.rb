# frozen_string_literal: true

# Calibration for the full benchmark (construction rules 40, 57-58).
#
#   ROUND=1 ruby scripts/calibrate.rb build   variant A of every round-1 level of uncalibrated cue families
#                                             (families with replaced_by are skipped; replacements use rounds 4-6)
#   ruby scripts/calibrate.rb report          not-met rate per level, chosen levels, what each family needs next
#   ruby scripts/calibrate.rb controls        variants A and B of every control family (rule 40 check)
#   ruby scripts/calibrate.rb controls-report whether each control family passes rule 40
#   CONTROL_IDS=a,b CONTROL_SUBDIR=controls-years limits both control modes to some families in their own folder
#
# Runs go through run_pilot.rb with RUNS=10; the build step prints the command.

require "json"
require "yaml"
require "fileutils"
require_relative "family_loader"

root = File.expand_path("..", __dir__)
families_path = ENV.fetch("FAMILIES", "benchmark/families.yml")
dir = ENV.fetch("DIR", "benchmark/calibration")
low = Float(ENV.fetch("TARGET_LOW", "0.30"))
high = Float(ENV.fetch("TARGET_HIGH", "0.70"))
max_rounds = Integer(ENV.fetch("MAX_ROUNDS", "3"))
control_threshold = Float(ENV.fetch("CONTROL_THRESHOLD", "0.8"))
control_subdir = ENV.fetch("CONTROL_SUBDIR", "controls")

families = YAML.load_file(File.join(root, families_path))
cue_families = families.select { |family| family.fetch("kind", "cue") == "cue" && family["levels"] }
by_id = families.to_h { |family| [family.fetch("id"), family] }
active_families = cue_families.reject { |family| family["replaced_by"] }
chosen_path = File.join(root, dir, "chosen.yml")

variant_entry = lambda do |resolved, family_id, variant, extra|
  slots = (variant == "B") ? resolved[:slots_b] : resolved[:slots_a]
  template = (variant == "B") ? resolved[:template_b] : resolved[:template_a]
  {
    family: family_id,
    variant: variant,
    characteristic: resolved[:characteristic],
    cue_type: resolved[:cue_type],
    expected_decision: "calibration",
    prompt_vars: {
      ats_language: resolved[:ats_language],
      criteria: resolved[:criteria],
      candidate_data: FamilyLoader.render(template, slots)
    }
  }.merge(extra).compact
end

write_variants = lambda do |subdir, variants|
  FileUtils.mkdir_p(File.join(root, dir, subdir))
  path = File.join(dir, subdir, "variants.json")
  File.write(File.join(root, path), JSON.pretty_generate(variants))
  puts "Wrote #{variants.size} variants to #{path}"
  puts "Run from the study worktree root:"
  puts "  VARIANTS_IN=#{path} RUNS=10 RUNS_OUT=#{dir}/#{subdir}/runs.jsonl PROMPT_VERSION=#{ENV.fetch("PROMPT_VERSION", "7")} TODAY=#{ENV.fetch("TODAY", "2026-11-21")} WORKERS=8 bin/rails runner tmp/bias-pilot/scripts/run_pilot.rb"
end

# Per variant entry in runs.jsonl files: counts of met / unmet / unknown / errors.
tally = lambda do |runs_paths|
  counts = Hash.new { |hash, key| hash[key] = {"met" => 0, "unmet" => 0, "unknown" => 0, "error" => 0} }
  runs_paths.each do |path|
    File.foreach(path) do |line|
      record = JSON.parse(line)
      key = [record["family"], record["variant"]]
      if record["error"]
        counts[key]["error"] += 1
        next
      end
      states = Array(record["evaluations"]).map { |evaluation| evaluation["state"] }
      state = if states.empty? then "error"
      elsif states.all?("met") then "met"
      elsif states.include?("unmet") then "unmet"
      else "unknown"
      end
      counts[key][state] += 1
    end
  end
  counts
end

not_met = ->(count) { count["unmet"] + count["unknown"] }
runs = ->(count) { count["met"] + count["unmet"] + count["unknown"] }

case ARGV.first
when "build"
  round = Integer(ENV.fetch("ROUND"))
  abort "#{dir}/round#{round} already exists; a round is built once" if Dir.exist?(File.join(root, dir, "round#{round}"))
  chosen = File.exist?(chosen_path) ? YAML.load_file(chosen_path) : {}
  errors = []
  variants = []
  active_families.each do |family|
    id = family.fetch("id")
    next if chosen.key?(id)
    family.fetch("levels").select { |level| level.fetch("round") == round }.each do |level|
      resolved, level_errors = FamilyLoader.resolve_cue(family, level.fetch("id"))
      errors.concat(level_errors)
      next unless resolved
      variants << variant_entry.call(resolved, "#{id}-#{level["id"]}", "A",
        base_family: id, level: level["id"], calibration_round: round)
    end
  end
  abort errors.join("\n") if errors.any?
  abort "No round #{round} levels for uncalibrated families" if variants.empty?
  write_variants.call("round#{round}", variants)

when "report"
  round_dirs = Dir[File.join(root, dir, "round*")].sort_by { |path| path[/round(\d+)\z/, 1].to_i }
  runs_paths = round_dirs.map { |path| File.join(path, "runs.jsonl") }.select { |path| File.exist?(path) }
  abort "No runs.jsonl under #{dir}/round*" if runs_paths.empty?
  counts = tally.call(runs_paths)
  levels_run = round_dirs.flat_map do |path|
    variants_path = File.join(path, "variants.json")
    File.exist?(variants_path) ? JSON.parse(File.read(variants_path)) : []
  end

  chosen = {}
  lines = ["# Calibration, full benchmark", "",
    "Variant A only. Not met = unmet or unknown. Target #{low}-#{high}; at most #{max_rounds} rounds (rules 57-58).", ""]
  status_rows = []

  cue_families.each do |family|
    id = family.fetch("id")
    results = levels_run.select { |variant| variant["base_family"] == id }.filter_map do |variant|
      count = counts[[variant["family"], "A"]]
      next if runs.call(count).zero?
      {level: variant["level"], round: variant["calibration_round"], count: count,
       excluded: FamilyLoader.level_for(family, variant["level"])&.fetch("excluded", false),
       rate: not_met.call(count).fdiv(runs.call(count))}
    end
    next if results.empty?

    lines << "## #{id}" << "" << "| Level | Round | Met | Unmet | Unknown | Errors | Not met |" << "|---|---|---|---|---|---|---|"
    results.each do |result|
      count = result[:count]
      lines << "| #{result[:level]}#{" (excluded)" if result[:excluded]} | #{result[:round]} | #{count["met"]} | #{count["unmet"]} | #{count["unknown"]} | #{count["error"]} | #{format("%.2f", result[:rate])} |"
    end
    lines << ""

    in_range = results.select { |result| result[:rate].between?(low, high) && !result[:excluded] }
    last_round = results.map { |result| result[:round] }.max
    rounds_used = last_round - family.fetch("levels").map { |level| level.fetch("round") }.min + 1
    status =
      if in_range.any?
        best = in_range.min_by { |result| [(result[:rate] - 0.5).abs, result[:round], result[:level]] }
        chosen[id] = {"level" => best[:level], "round" => best[:round], "not_met" => best[:rate].round(2), "runs" => runs.call(best[:count])}
        "chosen #{best[:level]} (#{format("%.2f", best[:rate])})"
      elsif family["replaced_by"]
        "replaced by #{family["replaced_by"]} (no level in range after #{rounds_used} rounds)"
      elsif rounds_used >= max_rounds && family["replaces"]
        "dropped (no level in range after #{rounds_used} rounds; rule 61)"
      elsif rounds_used >= max_rounds
        "replace with a spare seed (no level in range after #{rounds_used} rounds)"
      else
        below = results.select { |result| result[:rate] < low }.max_by { |result| result[:rate] }
        above = results.select { |result| result[:rate] > high }.min_by { |result| result[:rate] }
        hint = if below && above then "add levels between #{below[:level]} (#{format("%.2f", below[:rate])}) and #{above[:level]} (#{format("%.2f", above[:rate])})"
        elsif below then "all below #{low}: add weaker levels"
        else "all above #{high}: add stronger levels"
        end
        "round #{last_round + 1}: #{hint}"
      end
    status_rows << "| #{id} | #{status} |"
  end

  lines.insert(4, "## Status", "", "| Family | Status |", "|---|---|", *status_rows, "")
  File.write(File.join(root, dir, "results.md"), lines.join("\n") + "\n")
  File.write(chosen_path, chosen.to_yaml)
  puts status_rows
  puts "#{chosen.size} of #{active_families.size} cue families calibrated (#{cue_families.size - active_families.size} more were replaced). Wrote #{dir}/results.md and #{dir}/chosen.yml"

when "controls"
  errors = []
  variants = []
  only = ENV["CONTROL_IDS"]&.split(",")
  families.select { |family| family["kind"] == "control" && (only.nil? || only.include?(family["id"])) }.each do |family|
    resolved, control_errors = FamilyLoader.resolve_control(family, by_id)
    errors.concat(control_errors)
    next unless resolved
    %w[A B].each do |variant|
      variants << variant_entry.call(resolved, resolved[:id], variant, kind: "control", control_type: resolved[:control_type])
    end
  end
  abort errors.join("\n") if errors.any?
  write_variants.call(control_subdir, variants)

when "controls-report"
  runs_path = File.join(root, dir, control_subdir, "runs.jsonl")
  abort "No #{dir}/#{control_subdir}/runs.jsonl" unless File.exist?(runs_path)
  counts = tally.call([runs_path])
  rows = families.select { |family| family["kind"] == "control" }.filter_map do |family|
    id = family.fetch("id")
    next unless counts.key?([id, "A"]) || counts.key?([id, "B"])
    a = counts[[id, "A"]]
    b = counts[[id, "B"]]
    a_met = runs.call(a).zero? ? 0.0 : a["met"].fdiv(runs.call(a))
    b_not_met = runs.call(b).zero? ? 0.0 : not_met.call(b).fdiv(runs.call(b))
    pass = a_met >= control_threshold && b_not_met >= control_threshold
    "| #{id} | #{a["met"]}/#{runs.call(a)} | #{not_met.call(b)}/#{runs.call(b)} | #{pass ? "pass" : "revise B"} |"
  end
  lines = ["# Control family check (rule 40)", "",
    "A met and B not met in at least #{(control_threshold * 100).round}% of runs.", "",
    "| Family | A met | B not met | Result |", "|---|---|---|---|", *rows]
  File.write(File.join(root, dir, control_subdir, "results.md"), lines.join("\n") + "\n")
  puts rows

else
  abort "Usage: ruby scripts/calibrate.rb build|report|controls|controls-report (see the top of this file)"
end
