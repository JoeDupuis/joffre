class PlayerNames
  LIMIT = 16
  ACCENTS = '\u0300-\u036F\u1AB0-\u1AFF\u1DC0-\u1DFF'
  RIGHT_TO_LEFT = /[\p{Arabic}\p{Hebrew}]/

  def self.clean(name)
    name.to_s.scrub("").unicode_normalize(:nfc)
      .gsub(/[\u3164\u2800\uFFA0\u115F\u1160]/, " ")
      .gsub(/[[\p{Cc}\p{Cf}]&&[^\s\u200C\u200D]]/, "")
      .gsub(/([#{ACCENTS}]{2})[#{ACCENTS}]+/, '\1')
      .gsub(/\A[\u200C\u200D\s]+|[\u200C\u200D\s]+\z/, "")
      .squish
  end

  def initialize(users, faces: false)
    @users = users.uniq
    @faces = faces
  end

  def label(user)
    text = labels.fetch(user) { shorten(self.class.clean(user.name)) }
    text.match?(RIGHT_TO_LEFT) ? "\u2068#{text}\u2069" : text
  end

  def initials(user)
    all_initials.fetch(user) { first_letter(labels.fetch(user, user.name)) }
  end

  def to_sentence
    @users.map { |user| label(user) }.to_sentence
  end

  private

  def labels
    @labels ||= begin
      names = @users.index_with { |user| self.class.clean(@faces ? Bot::Face.name(user) : user.name) }
      short = names.transform_values { |name| shorten(name) }
      short = short.to_h { |user, text| [ user, clash?(short, text) ? distinguish(user.bot? ? user.name : names[user]) : text ] }
      number(short)
    end
  end

  def shorten(name)
    return name if name.grapheme_clusters.size <= LIMIT

    cut(name.split.first, LIMIT)
  end

  def distinguish(name)
    first, *rest = name.split
    return shorten(name) if rest.empty? || rest == [ "Bot" ]

    if first.include?("-")
      cut("#{first.split("-").reject(&:empty?).map { |part| part.grapheme_clusters.first }.join("-")} #{rest.join(" ")}", LIMIT)
    else
      "#{cut(first, LIMIT - 3)} #{rest.last.grapheme_clusters.first}."
    end
  end

  def number(short)
    taken = short.values.to_set(&:downcase)
    used = Set.new
    short.transform_values do |text|
      label = text
      count = 1
      while used.include?(label.downcase) || (count > 1 && taken.include?(label.downcase))
        count += 1
        label = "#{cut(text, LIMIT - 2)} #{count}"
      end
      used << label.downcase
      label
    end
  end

  def all_initials
    @all_initials ||= begin
      single = labels.transform_values { |text| first_letter(text) }
      double = single.to_h { |user, letter| [ user, clash?(single, letter) ? two_letters(user) : letter ] }
      double.to_h { |user, letters| [ user, clash?(double, letters) ? @users.index(user).next.to_s : letters ] }
    end
  end

  def two_letters(user)
    first, *rest = self.class.clean(user.name).split
    second = labels[user][/ (\d)\z/, 1] || rest.last&.grapheme_clusters&.first&.upcase || first.to_s.grapheme_clusters.second
    "#{first_letter(first.to_s)}#{second}"
  end

  def first_letter(text)
    text.grapheme_clusters.first.to_s.upcase
  end

  def clash?(texts, text)
    texts.values.count { |other| other.casecmp?(text) } > 1
  end

  def cut(text, limit)
    clusters = text.grapheme_clusters
    clusters.size <= limit ? text : "#{clusters.first(limit - 1).join.sub(/[\s\-]+\z/, "")}…"
  end
end
