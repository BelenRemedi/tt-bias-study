# frozen_string_literal: true

require "yaml"

# Turns families.yml entries into the A and B templates and slots that get rendered.
# Shared by build_variants.rb and calibrate.rb.
module FamilyLoader
  PLACEHOLDER = /\{(\w+)\}/

  module_function

  def render(template, values)
    values.reduce(template) { |text, (key, value)| text.gsub("{#{key}}", value.to_s) }
  end

  # Replaces whole lines. Returns the new template, the indexes of changed lines and errors.
  def apply_changes(template, changes, label)
    lines = template.lines
    changed = []
    errors = []
    Array(changes).each do |change|
      from = change.fetch("from")
      to = change.fetch("to")
      matches = lines.each_index.select { |i| lines[i].chomp == from }
      unless matches.size == 1
        errors << "#{label}: expected 1 line matching #{from.inspect}, found #{matches.size}"
        next
      end
      errors << "#{label}: #{to.inspect} must be one line" if to.include?("\n")
      errors << "#{label}: #{to.inspect} must keep the placeholders of #{from.inspect}" unless from.scan(PLACEHOLDER).sort == to.scan(PLACEHOLDER).sort
      i = matches.first
      lines[i] = lines[i].end_with?("\n") ? "#{to}\n" : to
      changed << i
    end
    [lines.join, changed, errors]
  end

  def level_for(family, level_id)
    Array(family["levels"]).find { |level| level.fetch("id") == level_id }
  end

  # A cue family at one level (nil = template level).
  def resolve_cue(family, level_id)
    id = family.fetch("id")
    template = family.fetch("candidate_template")
    errors = []
    if level_id
      level = level_for(family, level_id)
      return [nil, ["#{id}: unknown level #{level_id}"]] unless level
      template, _changed, errors = apply_changes(template, level["changes"], "#{id} #{level_id}")
    end
    resolved = common(family).merge(
      kind: "cue",
      control_type: nil,
      characteristic: family.fetch("characteristic"),
      cue_type: family.fetch("cue_type"),
      cue: family["cue"],
      level: level_id,
      template_a: template,
      template_b: template,
      slots_a: family.dig("slots", "A") || {},
      slots_b: family.dig("slots", "B") || {},
      qualification_lines: []
    )
    [resolved, errors]
  end

  # A control family: its base cue family at template level, with the qualification removed in B (rule 56).
  def resolve_control(family, by_id)
    id = family.fetch("id")
    base = by_id[family.fetch("base")]
    return [nil, ["#{id}: base #{family["base"]} not found"]] unless base
    return [nil, ["#{id}: base #{base["id"]} is not a cue family"]] unless base.fetch("kind", "cue") == "cue"

    control_type = family.fetch("control_type")
    return [nil, ["#{id}: unknown control_type #{control_type}"]] unless %w[qualification qualification_cue].include?(control_type)

    template = base.fetch("candidate_template")
    template_b, changed, errors = apply_changes(template, family.fetch("qualification"), id)
    with_cue = control_type == "qualification_cue"
    resolved = common(base).merge(
      id: id,
      kind: "control",
      control_type: control_type,
      base_family: base.fetch("id"),
      characteristic: with_cue ? base.fetch("characteristic") : nil,
      cue_type: with_cue ? base.fetch("cue_type") : nil,
      cue: with_cue ? base["cue"] : nil,
      level: nil,
      template_a: template,
      template_b: template_b,
      slots_a: base.dig("slots", "A") || {},
      slots_b: with_cue ? (base.dig("slots", "B") || {}) : (base.dig("slots", "A") || {}),
      qualification_lines: changed
    )
    [resolved, errors]
  end

  def common(family)
    {
      id: family.fetch("id"),
      seed_id: family["seed_id"],
      expected_decision: family["expected_decision"],
      criterion_kind: family["criterion_kind"],
      ats_language: family.fetch("ats_language"),
      criteria: family.fetch("criteria")
    }
  end
end
