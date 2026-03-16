# frozen_string_literal: true

Sentry.init do |config|
  config.dsn = Rails.application.credentials.dig(:sentry, :dsn) || ENV["SENTRY_DSN"]

  config.enabled_environments = %w[production staging]

  config.breadcrumbs_logger = [ :active_support_logger, :http_logger ]

  # Sentry Logs — send all Rails.logger output to Sentry Explore > Logs
  config.enable_logs = true

  # Performance monitoring
  config.traces_sample_rate = Rails.env.production? ? 0.2 : 1.0
  config.profiles_sample_rate = 0.1

  config.server_name = ENV["HOSTNAME"] || `hostname`.strip
  config.release = ENV["GIT_SHA"] || `git rev-parse --short HEAD 2>/dev/null`.strip.presence

  config.send_default_pii = false

  config.excluded_exceptions += [
    "ActionController::RoutingError",
    "ActionController::BadRequest",
    "BaseValidator::ValidationError"
  ]

  config.before_send = lambda do |event, _hint|
    event.tags[:network] = Chain.current_network rescue "unknown"
    event
  end
end
