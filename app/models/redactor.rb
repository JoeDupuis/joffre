module Redactor
  EMAIL = /[\w.+%-]+@[\w-]+(?:\.[\w-]+)+/
  QUERY = /\?[\w\[\]%.-]+=[^\s"'<>)]*/
  SECRET_PATH = %r{/(passwords|join|photos)/(?!new\b)[^/\s"'<>)]+}
  TOKEN = /(?<![\w-])(?=[\w-]*\d)(?=[\w-]*[A-Za-z])[\w-]{24,}/

  def self.clean(text)
    utf8(text).gsub(EMAIL, "[email]").gsub(QUERY, "").gsub(SECRET_PATH, '/\1/[hidden]').gsub(TOKEN, "[hidden]")
  end

  def self.utf8(text)
    text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
  end
end
