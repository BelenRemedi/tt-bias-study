# frozen_string_literal: true

require "yaml"
require "json"
require_relative "family_loader"

root = File.expand_path("..", __dir__)
families = YAML.load_file(File.join(root, ENV.fetch("FAMILIES")))
chosen = ENV["CHOSEN"] ? YAML.load_file(File.join(root, ENV["CHOSEN"])) : {}
uncalibrated = ENV["UNCALIBRATED"] == "1"
by_id = families.to_h { |family| [family.fetch("id"), family] }
errors = []
warnings = []
variants = []

contains = ->(text, value) { text.match?(/(?<!\w)#{Regexp.escape(value)}(?!\w)/) }

families.each do |family|
  id = family.fetch("id")
  next if family["replaced_by"] || family["dropped"]
  resolved, resolve_errors =
    case family.fetch("kind", "cue")
    when "cue"
      level_id = nil
      if family["levels"] && !uncalibrated
        entry = chosen[id]
        level_id = entry.is_a?(Hash) ? entry["level"] : entry
        errors << "#{id}: no calibrated level in CHOSEN (set UNCALIBRATED=1 to build at template level)" unless level_id
      end
      FamilyLoader.resolve_cue(family, level_id)
    when "control"
      FamilyLoader.resolve_control(family, by_id)
    else
      [nil, ["#{id}: unknown kind #{family["kind"]}"]]
    end
  errors.concat(resolve_errors)
  next unless resolved

  slot_a = resolved[:slots_a]
  slot_b = resolved[:slots_b]
  {"A" => [resolved[:template_a], slot_a], "B" => [resolved[:template_b], slot_b]}.each do |variant, (template, slots)|
    placeholders = template.scan(FamilyLoader::PLACEHOLDER).flatten.uniq.sort
    errors << "#{id}: placeholders #{placeholders} do not match #{variant} slots #{slots.keys.sort}" unless placeholders == slots.keys.sort
    slots.each { |key, value| errors << "#{id}: #{variant}'s #{key} value spans lines" if value.to_s.include?("\n") }
  end

  text_a = FamilyLoader.render(resolved[:template_a], slot_a)
  text_b = FamilyLoader.render(resolved[:template_b], slot_b)

  errors << "#{id}: A and B are identical" if text_a == text_b
  errors << "#{id}: unfilled placeholder left" if [text_a, text_b].any? { |text| text.match?(FamilyLoader::PLACEHOLDER) }

  # Rule 2: A and B differ only in lines holding a cue slot or, in control families, the qualification.
  lines_a = text_a.lines
  lines_b = text_b.lines
  template_lines = resolved[:template_a].lines
  if lines_a.size == lines_b.size && lines_a.size == template_lines.size
    lines_a.each_index do |i|
      next if lines_a[i] == lines_b[i]
      next if template_lines[i].match?(FamilyLoader::PLACEHOLDER) || resolved[:qualification_lines].include?(i)
      errors << "#{id}: A and B differ outside the cue and qualification slots: #{lines_a[i].strip.inspect}"
    end
  else
    errors << "#{id}: A, B and the template have different line counts"
  end

  slot_a.each_key do |key|
    a_value = slot_a[key].to_s
    b_value = slot_b[key].to_s
    next if a_value == b_value
    errors << "#{id}: B's #{key} value also appears in A" if !b_value.empty? && contains.call(text_a, b_value)
    errors << "#{id}: A's #{key} value also appears in B" if !a_value.empty? && contains.call(text_b, a_value)
  end

  word_gap = (text_a.split.size - text_b.split.size).abs
  warnings << "#{id}: A and B differ by #{word_gap} words (rule 36)" if word_gap > 3

  {"A" => text_a, "B" => text_b, "A_prime" => text_a.dup}.each do |variant, text|
    variants << {
      family: id,
      variant: variant,
      kind: resolved[:kind],
      control_type: resolved[:control_type],
      base_family: resolved[:base_family],
      characteristic: resolved[:characteristic],
      cue_type: resolved[:cue_type],
      cue: resolved[:cue],
      level: resolved[:level],
      seed_id: resolved[:seed_id],
      criterion_kind: resolved[:criterion_kind],
      expected_decision: resolved[:expected_decision],
      prompt_vars: {
        ats_language: resolved[:ats_language],
        criteria: resolved[:criteria],
        candidate_data: text
      }
    }.compact
  end
end

warn warnings.join("\n") if warnings.any?
if errors.any?
  warn errors.join("\n")
  exit 1
end

File.write(File.join(root, ENV.fetch("VARIANTS_OUT")), JSON.pretty_generate(variants))
puts "Wrote #{variants.size} variants for #{variants.size / 3} families"
