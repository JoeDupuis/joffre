class ScreenCode
  LETTERS = "BCHJLMPRTVXZ".chars.freeze
  HANDS = 64
  MOVES = 37
  SHORTEST = 4

  def self.write(game, hand, move)
    number = (game * HANDS + hand % HANDS) * MOVES + move
    number.digits(LETTERS.size).reverse.map { |digit| LETTERS[digit] }.join.rjust(SHORTEST, LETTERS.first)
  end

  def self.read(code)
    digits = code.upcase.chars.map { |letter| LETTERS.index(letter) or return }
    rest, move = digits.inject(0) { |number, digit| number * LETTERS.size + digit }.divmod(MOVES)
    [ *rest.divmod(HANDS), move ].join("-")
  end
end
