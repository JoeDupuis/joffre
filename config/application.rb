require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Joffre
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks tracing tracing.rb])

    config.i18n.available_locales = %i[en fr]
    config.i18n.default_locale = :en
    config.i18n.fallbacks = [ :en ]

    config.x.booted_at = Time.now.floor
    config.x.table_pace = 1
    config.x.gravatar = false
    config.x.portraits = { "brown" => "brown-0-glasses", "red" => "red-0-glasses" }
    config.x.release = ENV["KAMAL_VERSION"]

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    config.x.contact_email = "contact@joffre.ca"
  end
end
