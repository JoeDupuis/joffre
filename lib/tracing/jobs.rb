module Tracing
  module Jobs
    extend ActiveSupport::Concern

    included do
      class_attribute :traced, default: true
      attr_accessor :trace_parent

      around_perform do |job, perform|
        next perform.call unless job.class.traced

        due = job.scheduled_at || job.enqueued_at
        Tracing.record(
          "job", job.class.name,
          id: job.job_id,
          parent: job.trace_parent,
          attempt: job.executions,
          wait_ms: due && ((Time.current - due) * 1000).clamp(0..).round,
          user: job.arguments.grep(User).first&.id,
          game: job.arguments.grep(Game).first&.id
        ) { perform.call }
      end
    end

    def serialize
      super.merge("trace_parent" => trace_parent || Tracing.current&.[](:id))
    end

    def deserialize(data)
      super
      self.trace_parent = data["trace_parent"]
    end
  end
end
