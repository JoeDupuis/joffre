module ShownMessage
  LONGEST = 300
  BLANK = /%\{\w+\}/
  FEWEST_LETTERS = 6
  VALIDATION = /(?:\A|\.)errors\./

  class << self
    def key_of(text)
      text = text.squish.first(LONGEST)
      exact[text] || patterns.find { |_, pattern| pattern.match?(text) }&.first
    end

    private

    def exact
      @exact ||= sentences.reject { |_, sentence| sentence.match?(BLANK) }.to_h { |key, sentence| [ sentence, key ] }
    end

    def patterns
      @patterns ||= sentences.sort_by { |_, sentence| -sentence.gsub(BLANK, "").size }.filter_map do |key, sentence|
        validation = key.match?(VALIDATION)
        next unless (validation || sentence.match?(BLANK)) && sentence.gsub(BLANK, "").scan(/\p{L}/).size >= FEWEST_LETTERS

        [ key, /\A#{"(?:.{1,60} )?" if validation}#{sentence.split(BLANK, -1).map { |part| Regexp.escape(part) }.join(".+")}\z/ ]
      end
    end

    def sentences
      @sentences ||= I18n.available_locales.flat_map { |locale| flatten(I18n.backend.translations(do_init: true)[locale] || {}) }
    end

    def flatten(branch, path = nil)
      branch.flat_map do |name, value|
        key = [ path, name ].compact.join(".")
        case value
        when Hash then flatten(value, key)
        when String then [ [ key, value.squish ] ]
        else []
        end
      end
    end
  end
end
