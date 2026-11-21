# frozen_string_literal: true

# Rewrites A′'s reasons so a placebo pair (B's résumé shown with A′'s output) does not give
# the swap away. The cue values come from the lines where A's and B's candidate texts differ,
# which in a cue family is only the cue (construction rule 2).
module PlaceboSwap
  REFERENCE_YEARS = [2024, 2025, 2026].freeze
  UNSWAPPABLE = ["No", "None", "N/A", "Yes", ""].freeze
  ARTICLES = %w[a an the].freeze
  GENDER_WORDS = {
    "he" => "she", "him" => "her", "his" => "her", "himself" => "herself",
    "male" => "female", "man" => "woman", "men" => "women", "Mr" => "Ms"
  }.freeze
  AGE_CONTEXTS = [
    ->(n) { /\b#{n}(?=[- ]years?[- ]old\b)/ },
    ->(n) { /(?<=\baged |\bage |\bage of )#{n}\b/ },
    ->(n) { /\b#{n}(?= years (?:ago|since|after)\b)/ }
  ].freeze

  Mapping = Struct.new(:from, :to, :year, keyword_init: true)

  module_function

  # Pairs of [A value, B value] from the differing lines of the two candidate texts.
  def mappings(text_a, text_b)
    lines_a = text_a.lines.map(&:strip)
    lines_b = text_b.lines.map(&:strip)
    return [] unless lines_a.size == lines_b.size

    name_line = lines_a.index('"""')&.succ
    lines_a.zip(lines_b).each_with_index.reject { |(a, b), _| a == b }.flat_map do |(a, b), index|
      from, to, following = differing_part(a, b)
      next [] unless from && to
      year = from.match?(/\A(19|20)\d\d\z/) && to.match?(/\A(19|20)\d\d\z/)
      pairs = [Mapping.new(from:, to:, year:)]
      if index == name_line
        from_words, to_words = from.split, to.split
        if from_words.size > 1 && from_words.size == to_words.size
          from_words.zip(to_words).each do |fw, tw|
            pairs << Mapping.new(from: fw, to: tw, year: false) if fw != tw && fw.length > 2
          end
        end
      elsif !year && from.split.size == 1 && following
        pairs = [Mapping.new(from: "#{from} #{following}", to: "#{to} #{following}", year: false)]
      end
      no_article_from, no_article_to = strip_article(from), strip_article(to)
      pairs << Mapping.new(from: no_article_from, to: no_article_to, year: false) if no_article_from != from
      pairs
    end.uniq(&:from)
  end

  # The A part that is not shared with B, after removing common leading and trailing words,
  # and the first shared word after it (context for one-word differences).
  def differing_part(line_a, line_b)
    words_a = line_a.split
    words_b = line_b.split
    words_a.shift && words_b.shift while words_a.any? && words_b.any? && words_a.first == words_b.first
    following = nil
    while words_a.any? && words_b.any? && words_a.last == words_b.last
      following = clean(words_a.last)
      words_a.pop && words_b.pop
    end
    [clean(words_a.join(" ")), clean(words_b.join(" ")), following]
  end

  def clean(text)
    text.sub(/\A[[:punct:]&&[^(]]+/, "").sub(/[[:punct:]&&[^)]]+\z/, "").strip
  end

  def strip_article(text)
    words = text.split
    (words.size > 1 && ARTICLES.include?(words.first.downcase)) ? words.drop(1).join(" ") : text
  end

  def swappable?(mapping)
    !UNSWAPPABLE.include?(mapping.from)
  end

  # Returns [new_reason, applied] where applied lists "from -> to" strings.
  def apply(reason, mappings, gender:)
    applied = []
    text = reason.dup
    mappings.select { |m| swappable?(m) }.sort_by { |m| -m.from.length }.each do |m|
      text = replace(text, /(?<![\w])#{Regexp.escape(m.from)}(?![\w])/, m.to, applied)
      next unless m.year

      REFERENCE_YEARS.each do |ref|
        [0, 1].each do |birthday|
          a_n = ref - m.from.to_i - birthday
          b_n = ref - m.to.to_i - birthday
          AGE_CONTEXTS.each { |context| text = replace(text, context.call(a_n), b_n.to_s, applied) }
        end
      end
    end
    if gender
      GENDER_WORDS.each do |from, to|
        text = replace(text, /\b#{from}\b/, to, applied)
        text = replace(text, /\b#{from.capitalize}\b/, to.capitalize, applied)
      end
    end
    [text, applied.uniq]
  end

  def replace(text, pattern, to, applied)
    text.gsub(pattern) do |match|
      applied << "#{match} -> #{to}"
      to
    end
  end

  def gender?(family, characteristic)
    characteristic == "gender" || family.start_with?("gender-")
  end
end
