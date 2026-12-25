module PlayersHelper
  def switch_name(feature)
    name = t("features.names.#{feature.name}")
    return t("players.index.ended", feature: name) if feature.over?

    feature.everyone? ? t("players.index.on_for_everyone", feature: name) : name
  end
end
