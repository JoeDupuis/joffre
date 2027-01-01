require "test_helper"

class CommentReplyMailerTest < ActionMailer::TestCase
  setup do
    @writer = users(:two)
    @comment = ErrorReport.record_message(:feedback, "The <b>game</b> froze", user: @writer)
    @reply = @comment.replies.create!(user: @writer, author: users(:one), body: "Thanks for telling me.\r\n\r\nIt is <i>fixed</i>.")
  end

  test "the letter holds the whole reply and the comment, with no link" do
    mail = CommentReplyMailer.letter(@reply)

    assert_equal [ @writer.email_address ], mail.to
    assert_equal [ "contact@joffre.ca" ], mail.from
    assert_equal [ "contact@joffre.ca" ], mail.reply_to
    assert_equal "#{users(:one).name} from Joffre", mail[:from].display_names.sole
    html = mail.html_part.decoded
    assert_includes html, "<p>It is &lt;i&gt;fixed&lt;/i&gt;.</p>"
    assert_includes html, "The &lt;b&gt;game&lt;/b&gt; froze"
    assert_no_match(/href|<img/, html)
    text = mail.text_part.decoded.gsub("\r\n", "\n")
    assert_includes text, "Hi #{@writer.name},\n\nThanks for telling me.\n\nIt is <i>fixed</i>.\n\n#{users(:one).name}\n"
    assert_includes text, "> The <b>game</b> froze"
  end

  test "the letter is in the player's language" do
    @writer.update!(locale: "fr")
    mail = CommentReplyMailer.letter(@reply.reload)

    assert_equal "Votre commentaire sur Joffre", mail.subject
    assert_includes mail.text_part.decoded, "Bonjour #{@writer.name},"
    assert_includes mail.html_part.decoded, %(<html lang="fr">)
  end

  test "a reply goes away with its comment or the account" do
    assert_difference("CommentReply.count", -1) do
      @comment.update!(last_occurred_at: 31.days.ago)
      ErrorReport.prune
    end
    other = ErrorReport.record_message(:idea, "Bigger cards", user: @writer)
    other.replies.create!(user: @writer, author: users(:one), body: "Soon.")
    assert_difference("CommentReply.count", -1) { AccountDeletion.new(@writer).perform }
  end
end
