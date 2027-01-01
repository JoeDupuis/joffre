module CommentRepliesHelper
  def paragraphs(text)
    text.split(/\n{2,}/).map { |paragraph| safe_join(paragraph.split("\n"), tag.br) }
  end
end
