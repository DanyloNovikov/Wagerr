source "https://rubygems.org"

# ── Core ──
gem "rails", "~> 8.1.2"
gem "pg", "~> 1.5"
gem "puma", ">= 5.0"
gem "propshaft"
gem "bootsnap", require: false

# ── Frontend ──
gem "importmap-rails"
gem "turbo-rails"
gem "stimulus-rails"
gem "tailwindcss-rails"
gem "slim-rails"
gem "dartsass-rails"

# ── Auth & Authorization ──
gem "bcrypt", "~> 3.1.22"
gem "jwt"
gem "devise", "~> 4.9"
gem "cancancan"

# ── State Machine ──
gem "aasm"

# ── HTTP ──
gem "faraday"
gem "faraday-retry"

# ── Admin ──
gem "activeadmin"
gem "mission_control-jobs", "~> 1.1"

# ── Infrastructure ──
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"
gem "rack-attack"

# ── Monitoring ──
gem "sentry-ruby"
gem "sentry-rails"

# ── Deployment ──
gem "kamal", require: false
gem "thruster", require: false

# ── Platform ──
gem "tzinfo-data", platforms: %i[windows jruby]

group :development, :test do
  gem "dotenv-rails"
  gem "debug", platforms: %i[mri windows], require: "debug/prelude"

  # Security & Linting
  gem "bundler-audit", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
  gem "rubocop-performance", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-factory_bot", require: false

  # Testing
  gem "factory_bot_rails"
  gem "faker"
  gem "rspec-rails", "~> 7.0"
end

group :development do
  gem "web-console"
end

group :test do
  gem "capybara"
  gem "selenium-webdriver"
  gem "shoulda-matchers", "~> 6.0"
  gem "database_cleaner-active_record"
end
