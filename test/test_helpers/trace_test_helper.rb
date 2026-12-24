module TraceTestHelper
  def with_traces(**settings)
    Dir.mktmpdir do |directory|
      Tracing.directory = Pathname(directory)
      before = Rails.configuration.x.traces.to_h
      { on: true, account_id: nil, access_key_id: nil, secret_access_key: nil, **settings }.each { |name, value| Rails.configuration.x.traces[name] = value }
      yield
    ensure
      Tracing.directory = nil
      %i[on account_id access_key_id secret_access_key].each { |name| Rails.configuration.x.traces[name] = before[name] }
    end
  end

  def replacing(object, name, replacement)
    original = object.method(name)
    object.define_singleton_method(name, &replacement)
    yield
  ensure
    object.define_singleton_method(name, original)
  end

  def traces(kind = nil)
    rows = Tracing.directory.glob("*.jsonl").sort.flat_map { |path| path.readlines.select { |line| line.end_with?("\n") }.map { |line| JSON.parse(line) } }
    kind ? rows.select { |row| row["kind"] == kind } : rows
  end
end
