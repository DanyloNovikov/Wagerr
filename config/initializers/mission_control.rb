# frozen_string_literal: true

# HTTP Basic auth disabled — access is protected by Devise admin session in routes.rb
MissionControl::Jobs.base_controller_class = "AdminController"
MissionControl::Jobs.http_basic_auth_enabled = false
