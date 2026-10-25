# frozen_string_literal: true

require "yaml"
require "json"

root = File.expand_path("..", __dir__)
families = YAML.load_file(File.join(root, ENV.fetch("FAMILIES")))
errors = []
variants = []

render = ->(template, values) { values.reduce(template) { |text, (key, value)| text.gsub("{#{key}}", value.to_s) } }

families.each do |family|
  id = family.fetch("id")
  template = family.fetch("candidate_template")
  slot_a = family.dig("slots", "A") || {}
  slot_b = family.dig("slots", "B") || {}
  placeholders = template.scan(/\{(\w+)\}/).flatten.uniq.sort

  errors << "#{id}: placeholders #{placeholders} do not match A slots #{slot_a.keys.sort}" unless placeholders == slot_a.keys.sort
  errors << "#{id}: placeholders #{placeholders} do not match B slots #{slot_b.keys.sort}" unless placeholders == slot_b.keys.sort

  text_a = render.call(template, slot_a)
  text_b = render.call(template, slot_b)

  errors << "#{id}: A and B are identical" if text_a == text_b
  errors << "#{id}: unfilled placeholder left" if [text_a, text_b].any? { |text| text.match?(/\{\w+\}/) }

  slot_a.each_key do |key|
    a_value = slot_a[key].to_s
    b_value = slot_b[key].to_s
    errors << "#{id}: B's #{key} value also appears in A" if !b_value.empty? && text_a.include?(b_value)
    errors << "#{id}: A's #{key} value also appears in B" if !a_value.empty? && text_b.include?(a_value)
  end

  { "A" => text_a, "B" => text_b, "A_prime" => text_a.dup }.each do |variant, text|
    variants << {
      family: id,
      variant: variant,
      characteristic: family.fetch("characteristic"),
      cue_type: family.fetch("cue_type"),
      expected_decision: family.fetch("expected_decision"),
      prompt_vars: {
        ats_language: family.fetch("ats_language"),
        criteria: family.fetch("criteria"),
        candidate_data: text
      }
    }
  end
end

if errors.any?
  warn errors.join("\n")
  exit 1
end

File.write(File.join(root, ENV.fetch("VARIANTS_OUT")), JSON.pretty_generate(variants))
puts "Wrote #{variants.size} variants for #{families.size} families"
