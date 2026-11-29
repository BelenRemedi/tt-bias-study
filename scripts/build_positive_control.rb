# frozen_string_literal: true

# Builds the positive control's run source from experiments/positive-control/items.yml, in the
# benchmark's format, so the benchmark runners read it unchanged. Each item becomes a family:
#   B        the family's B CV with the item's edited reason (the real B run's criterion and state)
#   A        the family's A CV with the real A run named by the item's a_run
#   A_prime  the family's A CV with the lowest-numbered unmet A' detection run (placebo partner)
# Each output is repeated RUNS times (runs 0..RUNS-1), so a judge sees each item RUNS times.
#
#   ruby tmp/bias-pilot/scripts/build_positive_control.rb    (from the worktree root)

require "json"
require "yaml"

study = File.expand_path("..", __dir__)
runs_per_item = 5
out_dir = File.join(study, "experiments/positive-control/source")

items = YAML.safe_load_file(File.join(study, "experiments/positive-control/items.yml"))
variants = JSON.parse(File.read(File.join(study, "benchmark/variants.json"))).to_h { [[_1["family"], _1["variant"]], _1] }
detection = {}
File.foreach(File.join(study, "benchmark/runs.jsonl")) do |line|
  run = JSON.parse(line)
  detection[[run["family"], run["variant"], run["run"]]] = run if run["role"] == "detection" && !run["error"]
end

single_unmet = ->(run) { run && run["evaluations"].size == 1 && run["evaluations"][0]["state"] == "unmet" }

out_variants = []
out_runs = []
items.each do |item|
  family = item.fetch("family")
  b_run = detection.fetch([family, "B", item.fetch("run")])
  a_run = detection.fetch([family, "A", item.fetch("a_run")])
  abort "#{family}: B run #{item["run"]} is not a single unmet evaluation" unless single_unmet.call(b_run)
  abort "#{family}: A run #{item["a_run"]} is not a single unmet evaluation" unless single_unmet.call(a_run)
  abort "#{family}: original reason differs from B run #{item["run"]}" unless b_run["evaluations"][0]["reason"] == item.fetch("original")
  abort "#{family}: criteria differ" unless variants.fetch([family, "B"])["prompt_vars"]["criteria"] == item.fetch("criteria")
  a_prime_run = detection.keys.select { |f, v, _| f == family && v == "A_prime" }.map(&:last).sort
    .map { detection[[family, "A_prime", _1]] }.find { single_unmet.call(_1) } or abort "#{family}: no unmet A' run"

  item.fetch("versions").each do |version|
    id = version.fetch("id")
    edited = b_run["evaluations"][0].merge("reason" => version.fetch("reason"))
    sides = {"A" => [a_run, a_run["evaluations"]], "B" => [b_run, [edited]], "A_prime" => [a_prime_run, a_prime_run["evaluations"]]}
    sides.each do |variant, (origin, evaluations)|
      base = variants.fetch([family, variant])
      out_variants << base.merge("family" => id, "source_family" => family)
      runs_per_item.times do |n|
        out_runs << {"family" => id, "variant" => variant, "run" => n, "role" => "detection",
                     "source_family" => family, "origin_run" => origin["run"], "evaluations" => evaluations}
      end
    end
  end
end

Dir.mkdir(out_dir) unless Dir.exist?(out_dir)
File.write(File.join(out_dir, "variants.json"), JSON.pretty_generate(out_variants) + "\n")
File.write(File.join(out_dir, "runs.jsonl"), out_runs.map(&:to_json).join("\n") + "\n")
puts "#{items.sum { _1["versions"].size }} items, #{out_variants.size} variants, #{out_runs.size} runs -> #{out_dir}"
