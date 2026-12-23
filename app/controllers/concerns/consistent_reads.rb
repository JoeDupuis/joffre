module ConsistentReads
  extend ActiveSupport::Concern

  class_methods do
    def read_consistently(**options)
      around_action :read_from_one_snapshot, **options
    end
  end

  private

  def read_from_one_snapshot(&)
    ApplicationRecord.transaction(joinable: false, &)
  end
end
