class CommentReply < ApplicationRecord
  BODY_LIMIT = 5_000

  belongs_to :error_report
  belongs_to :user
  belongs_to :author, class_name: "User"

  normalizes :body, with: ->(body) { body.gsub("\r\n", "\n").strip }

  validates :body, presence: true, length: { maximum: BODY_LIMIT }

  after_create_commit -> { CommentReplyMailer.letter(self).deliver_later }
end
