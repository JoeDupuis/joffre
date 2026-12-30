class Trip < ApplicationRecord
  KEPT = 2.days
  STEPS = %w[ form_way form_server connect player cloudflare line front queries page rest back download ].freeze
  NOT_WAITED_FOR = %w[
    Games::SightingsController#create Games::MessageReadingsController#create
    PushSubscriptionsController#create AndroidVisitsController#create GlitchesController#create
  ].freeze
  PHONE_TIMES = %w[ wait_ms edge_ms origin_ms ].freeze
  SERVER_TIMES = %w[ ms line_ms front_ms ].freeze
  REDIRECTS = [ 301, 302, 303, 307, 308 ].freeze
  RENDERING = %w[ view layout partial ].freeze

  class << self
    def take(path)
      phones = {}
      servers = []
      path.each_line do |line|
        case line
        when /"kind":"request"/ then read(line) { |row| servers << kept_from(row) if worth_keeping?(row) }
        when /"kind":"browser","name":"(?:request|page)"/ then read(line) { |row| phones[row["id"]] ||= row if row["id"] && row.values_at(*PHONE_TIMES).all? }
        end
      end

      insert_all(servers) if servers.any?
      add_up(phones)
    end

    def prune
      where(time: ...KEPT.ago).delete_all
    end

    private

    def read(line)
      yield JSON.parse(line)
    rescue JSON::ParserError
      nil
    rescue StandardError => error
      Rails.error.report(error, handled: true)
    end

    def worth_keeping?(row)
      row["id"] && row["name"] && row.values_at(*SERVER_TIMES).all? && !row["prefetch"] && NOT_WAITED_FOR.exclude?(row["name"]) && Time.iso8601(row["time"]) > KEPT.ago
    end

    def kept_from(row)
      {
        request_id: row["id"], time: row["time"], turbo: row["turbo"], redirect: row["status"].in?(REDIRECTS),
        server: { **row.slice(*SERVER_TIMES, "sql_ms"), page_ms: [ rendering(row["spans"] || []), (row["view_ms"] if row["spans_dropped"]).to_f ].max.round(1) }
      }
    end

    def rendering(spans)
      queries = spans.select { |span| span["name"] == "sql" }
      free = 0
      spans.select { |span| span["name"].in?(RENDERING) }.sort_by { |span| span["at"] }.sum do |span|
        start = [ span["at"], free ].max
        finish = span["at"] + span["ms"]
        next 0 if finish <= start

        free = finish
        finish - start - queries.sum { |query| query["at"].between?(start, finish) ? query["ms"] : 0 }
      end.clamp(0..)
    end

    def add_up(phones)
      transaction do
        trips = where(counted: false, request_id: phones.keys).to_a
        forms = where(redirect: true, turbo: trips.filter_map(&:turbo)).group_by(&:turbo)
        trips.group_by { |trip| trip.time.in_time_zone(Feature::TIME_ZONE).to_date }.each do |date, that_day|
          TripDay.find_or_initialize_by(date:).add(that_day.map { |trip| trip.steps(phones[trip.request_id], forms.fetch(trip.turbo, [])) })
        end
        where(id: trips).update_all(counted: true)
      end
    end
  end

  def steps(phone, forms)
    wait, edge, origin, redirect = phone.values_at("wait_ms", "edge_ms", "origin_ms", "redirect_ms").map(&:to_f)
    rails, line, front, sql, page = server.values_at("ms", "line_ms", "front_ms", "sql_ms", "page_ms").map(&:to_f)
    form_server = forms.sum { |form| form.server["front_ms"] + form.server["ms"] }.clamp(0, redirect)
    out, back = both_ways(line - edge, edge + origin - line - front - rails)
    queries = sql.clamp(0, rails)
    page = page.clamp(0, rails - queries)

    STEPS.zip([
      redirect - form_server, form_server, phone["connect_ms"].to_f, [ wait - edge - origin, 0 ].max, edge,
      out, front, queries, page, rails - queries - page, back, phone["download_ms"].to_f
    ]).to_h
  end

  private

  def both_ways(out, back)
    return [ 0, [ out + back, 0 ].max ] if out.negative?
    return [ [ out + back, 0 ].max, 0 ] if back.negative?

    [ out, back ]
  end
end
