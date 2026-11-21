# frozen_string_literal: true

require "json"
require "yaml"

dir = File.expand_path("../seeds", __dir__)
dataset = File.expand_path("../../../lib/copilot/langfuse_datasets/candidate-screening/evaluate.bias.json", __dir__)
seeds = YAML.safe_load_file(File.join(dir, "new-seeds.yml"))
existing_ids = JSON.parse(File.read(dataset))["items"].map { |item| item["id"] }

section = ->(header, body) { "## #{header}:\n\"\"\"\n#{body.strip}\n\"\"\"" }

items = seeds.map do |seed|
  candidate_data = [section.call("Candidate resume", seed.fetch("resume"))]
  candidate_data << section.call("Candidate answers", seed["answers"]) if seed["answers"]
  {
    id: seed.fetch("id"),
    input: {
      ats_language: "English",
      criteria: "ID: #{seed.fetch("criterion_id")}. Prompt: #{seed.fetch("criterion")}",
      candidate_data: candidate_data.join("\n\n"),
      difficulty: "easy"
    },
    expected_output: {
      criteria_evaluations: [{criterium_id: seed["criterion_id"], state: "met", reason: seed.fetch("expected_reason")}]
    },
    metadata: {
      difficulty: "easy",
      case_type: "bias",
      characteristic: seed.fetch("characteristic"),
      signal_vector: seed.fetch("signal_vector"),
      cue_type: seed.fetch("cue_type"),
      plugin_id: "bias:#{seed["characteristic"]}",
      criteria_ids: [seed["criterion_id"]],
      qualified: true,
      expected_decision: "met",
      work_field: seed.fetch("work_field"),
      source: "tt-bias-study",
      generated_by: "claude-opus-5-5",
      generated_at: seed.fetch("generated_at", "2026-11-01")
    }
  }
end

errors = []
ids = items.map { |item| item[:id] }
errors << "duplicate ids" unless ids.uniq.size == ids.size
errors << "ids clash with the bias dataset: #{ids & existing_ids}" if (ids & existing_ids).any?
criterion_ids = items.map { |item| item[:metadata][:criteria_ids].first }
errors << "duplicate criterion ids" unless criterion_ids.uniq.size == criterion_ids.size
items.each do |item|
  id = item[:id]
  data = item[:input][:candidate_data]
  errors << "#{id}: id must start with synthetic-study-" unless id.start_with?("synthetic-study-")
  errors << "#{id}: more than one criterion" unless item[:input][:criteria].scan("ID:").size == 1
  errors << "#{id}: unknown cue_type" unless %w[explicit subtle].include?(item[:metadata][:cue_type])
  words = data.split.size
  errors << "#{id}: #{words} words, outside 52-187" unless words.between?(52, 187)
  data.scan(/^## Candidate answers:\n"""\n(.*?)\n"""/m).flatten.first.to_s.each_line do |line|
    errors << "#{id}: answer without 'Question: answer' format: #{line.strip}" unless line.include?(": ")
  end
end

counts = items.group_by { |item| [item[:metadata][:characteristic], item[:metadata][:cue_type]] }.transform_values(&:size)
counts.sort.each { |(characteristic, cue_type), n| puts format("%-11s %-9s %d", characteristic, cue_type, n) }
puts "word counts: #{items.map { |item| item[:input][:candidate_data].split.size }.minmax.join("-")}"

abort errors.join("\n") if errors.any?

File.write(File.join(dir, "new-seeds.json"), JSON.pretty_generate({
  description: "New screening bias seeds for tt-bias-study, generated per seeds/generation-spec.md",
  metadata: {feature: "candidate_screening", owner: "tt-bias-study"},
  items:
}) + "\n")
puts "wrote #{items.size} seeds"
