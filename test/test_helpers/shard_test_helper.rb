module ShardTestHelper
  def expected_seconds(_test)
    4
  end

  def runnable_methods
    return super unless ENV["SHARD"]

    super & ShardTestHelper.tests_for(ENV["SHARD"]).fetch(self, [])
  end

  def self.tests_for(shard)
    number, total = shard.split("/").map { |part| Integer(part) }
    raise ArgumentError, "SHARD must look like 1/6, not #{shard}" unless total&.positive? && number.between?(1, total)

    shards(total)[number - 1]
  end

  def self.shards(total)
    tests = ApplicationSystemTestCase.descendants.flat_map do |test_case|
      test_case.methods_matching(/^test_/).map { |test| [ test_case, test, test_case.expected_seconds(test) ] }
    end

    loads = Array.new(total) { [] }
    tests.sort_by { |test_case, test, seconds| [ -seconds, test_case.name, test ] }.each do |entry|
      loads.min_by { |load| load.sum(&:last) } << entry
    end

    loads.map { |load| load.group_by(&:first).transform_values { |entries| entries.map(&:second) } }
  end
end
