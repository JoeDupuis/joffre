require "fiddle"

class Bot::Solver
  SOURCE = Rails.root.join("ext/solver/solver.c")
  LIBRARY = Rails.root.join("vendor/solver/solver.so")
  LOCK = Mutex.new

  class << self
    def available?
      !function.nil?
    end

    def values(trump:, leader:, trick:, hands:)
      out = "\0" * (4 * 32)
      solve = function
      LOCK.synchronize { solve.call(trump, leader, trick.size, trick.pack("l*"), hands.pack("L*"), out) }
      out.unpack("l*").each_with_index.filter_map { |value, card| [ card, value ] if value > -100 }.to_h
    end

    def build
      FileUtils.mkdir_p(LIBRARY.dirname)
      system("cc", "-O2", "-shared", "-fPIC", "-o", LIBRARY.to_s, SOURCE.to_s, exception: false, err: File::NULL)
    end

    private

    def function
      return @function if defined?(@function)

      @function = LOCK.synchronize { load }
    end

    def load
      build unless LIBRARY.exist? && LIBRARY.mtime >= SOURCE.mtime
      return unless LIBRARY.exist?

      pointer = Fiddle::TYPE_VOIDP
      Fiddle::Function.new(Fiddle.dlopen(LIBRARY.to_s)["joffre_solve"], [ Fiddle::TYPE_INT, Fiddle::TYPE_INT, Fiddle::TYPE_INT, pointer, pointer, pointer ], Fiddle::TYPE_INT)
    rescue Fiddle::DLError
      nil
    end
  end
end
