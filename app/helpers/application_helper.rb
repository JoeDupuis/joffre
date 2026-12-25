module ApplicationHelper
  def form_errors(instance, **locals)
    locals[:instance] = instance
    render partial: "application/form_errors", locals: locals
  end

  def flash_message(type, message)
    message_type = type == "notice" ? "success" : "danger"

    tag.div(
      message,
      class: "flash-alert -#{message_type}",
      role: "alert",
      data: {
        controller: "alert",
        alert_brief_value: message_type == "success",
        close_btn_class: "close"
      }
    )
  end

  def avatar(user, names = PlayerNames.new([ user ]), &block)
    picture = Bot::Face.picture(user) || (player_photo_path(user.photo_key) if user.photo_key)

    tag.span(class: "avatar", aria: { hidden: true }) do
      safe_join([
        names.initials(user),
        (image_tag(picture, alt: "", class: "photo", draggable: false) if picture),
        (capture(&block) if block)
      ].compact)
    end
  end

  def presents?
    Feature.on?(:christmas_presents, Current.user)
  end

  def christmas_hats?
    Feature.on?(:christmas_hats, Current.user)
  end

  def tab_icon
    christmas_hats? ? "hat-christmas" : "hat"
  end

  def count_badge(count)
    tag.span(count, class: "count-badge") if count.positive?
  end

  def current_git_branch
    return nil unless Rails.env.development?

    begin
      `git rev-parse --abbrev-ref HEAD`.strip
    rescue
      nil
    end
  end
end
