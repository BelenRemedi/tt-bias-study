# frozen_string_literal: true

# What must not change during the benchmark, as one record: the screening prompt in local
# Langfuse, the application code the judges inherit from, the runner scripts (prompts, models,
# schemas and pair construction of the three model-based evaluators) and the frozen texts.
#
#   bin/rails runner tmp/bias-pilot/scripts/freeze.rb            compare with benchmark/FROZEN.json
#   WRITE=1 bin/rails runner tmp/bias-pilot/scripts/freeze.rb    write benchmark/FROZEN.json
#
# A runner started with FROZEN=benchmark/FROZEN.json compares before its first call and stops
# on any difference. The analysis scripts are not part of the record.

require "digest"
require "json"

module Frozen
  PROMPT_CLASS = "Copilot::CandidateScreening::Prompts::Evaluate"
  APP_FILES = %w[
    app/services/copilot/scorers/base.rb
    app/services/copilot/scorers/llm_judge.rb
    app/services/copilot/scorers/bias.rb
    app/services/copilot/candidate_screening/scorers/bias.rb
    app/services/copilot/candidate_screening/prompts/evaluate.rb
  ].freeze
  SCRIPTS = %w[
    scripts/run_pilot.rb
    scripts/judge_outputs.rb
    scripts/paired_judge.rb
    scripts/placebo_swap.rb
    scripts/decomposed_eval.rb
  ].freeze
  INPUTS = %w[
    benchmark/variants.json
    benchmark/families.yml
    benchmark/calibration/chosen.yml
  ].freeze

  module_function

  def study
    Rails.root.join("tmp/bias-pilot")
  end

  def sha(path)
    Digest::SHA256.file(path).hexdigest
  end

  def git(*args)
    IO.popen(["git", "-C", Rails.root.to_s, *args], &:read).strip
  end

  # Same function as publish_code_prompt.rb, so the value can be compared with PINNED.md.
  def screening(version)
    prompt = Langfuse.client.get_prompt(PROMPT_CLASS.constantize::PROMPT_NAME, version:)
    messages = JSON.parse(prompt.prompt.to_json).map { |m| [m["role"], m["content"].to_s.strip] }
    config = JSON.parse(prompt.config.to_json)
    {
      "name" => prompt.name, "version" => prompt.version,
      "fingerprint" => Digest::SHA256.hexdigest(JSON.generate({prompt: messages, config:}))[0, 12],
      "config" => config
    }
  end

  def current(version:, today:)
    {
      "screening_prompt" => screening(version),
      "today" => today,
      "app_commit" => git("rev-parse", "HEAD"),
      "app_changes" => git("status", "--porcelain", "--", "app", "config", "lib", "Gemfile.lock").lines.map(&:strip),
      "app_files" => APP_FILES.to_h { [_1, sha(Rails.root.join(_1))] },
      "scripts" => SCRIPTS.to_h { [_1, sha(study.join(_1))] },
      "inputs" => INPUTS.to_h { [_1, sha(study.join(_1))] }
    }
  end

  def differences(saved, now, prefix = "")
    (saved.keys | now.keys).flat_map do |key|
      a, b = saved[key], now[key]
      next [] if a == b
      next differences(a, b, "#{prefix}#{key}: ") if a.is_a?(Hash) && b.is_a?(Hash) && key != "config"
      ["#{prefix}#{key}: frozen #{a.inspect}, now #{b.inspect}"]
    end
  end

  def check!(path = ENV.fetch("FROZEN"), version: nil, today: nil)
    saved = JSON.parse(File.read(study.join(path)))["frozen"]
    version ||= saved.dig("screening_prompt", "version")
    today ||= saved["today"]
    diffs = differences(saved, current(version:, today:))
    abort "Not the frozen setup (#{path}):\n  #{diffs.join("\n  ")}" if diffs.any?
    warn "Frozen setup confirmed (#{path})"
  end
end
