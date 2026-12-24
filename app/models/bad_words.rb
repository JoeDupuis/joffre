module BadWords
  LISTS = YAML.load_file(Rails.root.join("config/bad_words.yml")).freeze
  LOOKALIKES = { "@" => "a", "4" => "a", "3" => "e", "1" => "i", "!" => "i", "0" => "o", "5" => "s", "$" => "s", "7" => "t", "*" => "" }.freeze
  WORD = /[\p{L}\p{M}\p{N}@$]+(?:[!*]+[\p{L}\p{M}\p{N}@$]+)*/
  SPELLED_OUT = /(?<![\p{L}\p{N}])\p{L}(?:[\s.\-_*]+\p{L}(?![\p{L}\p{N}])){2,}/

  class << self
    def hide(text)
      text.gsub(phrases) { |phrase| phrase.gsub(WORD) { |word| stars(word) } }
        .gsub(SPELLED_OUT) { |letters| bad?(letters.gsub(/[^\p{L}]/, "")) ? stars(letters) : letters }
        .gsub(WORD) { |word| bad?(word) ? stars(word) : word }
    end

    def in_name?(name)
      name.match?(phrases) || name.scan(WORD).any? { |word| bad?(word, words: name_words) } ||
        name.scan(SPELLED_OUT).any? { |letters| bad?(letters.gsub(/[^\p{L}]/, ""), words: name_words) }
    end

    private

    def bad?(word, words: chat_words)
      return false unless word.match?(/\p{L}/)

      forms = readings(word)
      forms.any? { |form| words.include?(form) || words.include?(form.delete_suffix("s")) || anywhere.match?(form) }
    end

    def readings(word)
      plain = fold(word)
      [ plain, plain.gsub(/(.)\1{2,}/, '\1\1'), plain.gsub(/(.)\1{2,}/, '\1') ].uniq
    end

    def fold(word)
      word.unicode_normalize(:nfkd).gsub(/\p{M}/, "").downcase.gsub(/[@431!05$7*]/, LOOKALIKES)
    end

    def stars(word)
      clusters = word.grapheme_clusters
      clusters.first + clusters.drop(1).map { |cluster| cluster.match?(/\s/) ? cluster : "*" }.join
    end

    def chat_words
      @chat_words ||= name_words + folded("chat_only")
    end

    def name_words
      @name_words ||= folded("everywhere")
    end

    def folded(list)
      LISTS.fetch(list).to_set { |word| fold(word) }
    end

    def anywhere
      @anywhere ||= Regexp.union(LISTS.fetch("inside_other_words"))
    end

    def phrases
      @phrases ||= /(?<!\p{L})(?:#{LISTS.fetch("phrases").map { |phrase| phrase.split.map { |word| Regexp.escape(word) }.join('[\s\-]+') }.join("|")})(?!\p{L})/i
    end
  end
end
