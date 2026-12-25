class LinkPreview
  attr_reader :sender

  def initialize(kind, sender:, name:)
    @kind = kind
    @sender = sender
    @name = name
  end

  def title
    I18n.t("link_previews.#{@kind}.title", name: @name)
  end

  def description
    I18n.t("link_previews.#{@kind}.description")
  end
end
