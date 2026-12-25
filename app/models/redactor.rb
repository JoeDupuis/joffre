module Redactor
  EMAIL = /[\w.+%-]+@[\w-]+(?:\.[\w-]+)+/
  QUERY = /\?[\w\[\]%.-]+=[^\s"'<>)]*/
  SECRET_PATH = %r{/(passwords|join/friend|join|photos)/(?!new\b)[^/\s"'<>)]+}
  TOKEN = /(?<![\w-])(?=[\w-]*\d)(?=[\w-]*[A-Za-z])[\w-]{24,}/
  QUOTED = /(?<!\w)(?:".*(?:"|\z)|'(?:[^']|(?<=\w)'(?=\w))*(?:'|\z)|`[^`]*(?:`|\z)|“[^”]*(?:”|\z)|‘[^’]*(?:’|\z)|«[^»]*(?:»|\z))/
  CODE_QUOTED = /\A.(?:[\w$]+(?:[.#][\w$]+)+|[a-z]+(?:[A-Z][a-z]*)+).\z/
  CODE = /(?<![A-Za-z0-9])(?:\d[\d ]{2,}\d|[A-Z0-9]{6}|[A-Z0-9]{8}|(?=[A-Za-z]*\d)(?:[A-Za-z0-9]{6}|[A-Za-z0-9]{8}))(?![A-Za-z0-9])/
  ADDRESS = /\S+@\S*/
  IPV4 = /(?<![\w.])\d{1,3}(?:\.\d{1,3}){3}(?!\w|\.\d)/
  IPV6 = /(?<![\w:])(?:(?:\h{1,4}:){4,7}\h{1,4}|(?:\h{1,4}(?::\h{1,4})*)?::(?:\h{1,4}(?::\h{1,4})*)?)(?![\w:])/
  PATH_PART = %r{(?<=/)[^/\s]+}
  PLAIN_PART = /\A(?:[a-z_-]{1,30}(?:\.(?:js|css|svg|png|mp3|woff2))?|\d{1,18})[:,.;)]?\z/
  FRAME = %r{\A\s*(?:from )?(?:[\w./@+-]*(?: \([\d.]+\) [\w./-]*)?(?:\.(?:rb|erb|jbuilder|ru|rake)|bin/\w+)|<internal:[\w./-]+>):\d+(?::in [`'][^`'"]*')?:?\s*\z|\A\s*(?:at )?(?:[\w$.<>*/ \[\]]*[@(])?[\w./-]+\.js(?::\d+){1,2}\)?\s*\z}
  RECORD = %r{#<GlobalID:\S+ @uri=#<URI::GID (gid://\S+?)>>}
  RUBY_QUOTED = /`([^`']*)'/
  CODE_NAME = /\b(method|variable|constant|attribute|with) '(\w+[?!=]?)'/
  KEPT = %r{(\b\h{8}(?:-\h{4}){3}-\h{12}\b|gid://[a-z]+/[A-Z][\w:]*/\d+|\b\d+(?:\.\d+)? ?ms\b|\bErrno::[A-Z\d]+\b|\bDELETE(?= /)|/\d{1,18}(?= \d{3}\b)|\bid=\d{1,18}\b)}

  class << self
    def clean(text, except: nil)
      utf8(text).gsub(EMAIL, "[email]").gsub(QUERY, "").gsub(SECRET_PATH, '/\1/[hidden]').gsub(TOKEN) { |token| except&.match?(token) ? token : "[hidden]" }
    end

    def clean_path(text)
      clean(text).gsub(PATH_PART) { |part| part.match?(PLAIN_PART) ? part : "[hidden]" }
    end

    def clean_words(text)
      hide_codes(hide_quotes(utf8(text))).squish
    end

    def clean_report(text)
      utf8(text).lines.chunk { |line| line.match?(FRAME) }.flat_map do |frames, lines|
        frames ? lines.map { |line| clean(line.strip) } : clean_sentence(lines.join)
      end.compact_blank.join("\n")
    end

    def utf8(text)
      text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
    end

    private

    def clean_sentence(text)
      text = text.squish.gsub(RECORD, '\1').gsub(RUBY_QUOTED, "'\\1'").gsub(CODE_NAME, '\1 \2')
      clean(hide_quotes(text), except: Tracing::ID).split(KEPT).each_with_index.map do |part, index|
        index.odd? ? part : hide_codes(part.gsub(IPV4, "[address]").gsub(IPV6, "[address]"))
      end.join
    end

    def hide_quotes(text)
      text.gsub(QUOTED) { |quoted| quoted.match?(CODE_QUOTED) ? quoted : "[hidden]" }
    end

    def hide_codes(text)
      clean_path(text.gsub(ADDRESS, "[email]").gsub(CODE, "[hidden]"))
    end
  end
end
