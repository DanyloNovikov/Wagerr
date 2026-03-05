# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.script_src  :self
    policy.style_src   :self, :unsafe_inline
    policy.img_src     :self, :https, :data
    policy.font_src    :self, :https, :data
    policy.connect_src :self, :https, "ws://localhost:*", "wss://localhost:*", "wss://*.starkzeal.com"
    policy.object_src  :none
    policy.frame_ancestors :none
  end

  # Generate a per-request nonce for script-src so inline scripts added by Rails
  # (e.g. importmap, Turbo) are allowed without broadening the policy to :unsafe_inline.
  config.content_security_policy_nonce_generator = ->(request) { request.session.id.to_s }
  config.content_security_policy_nonce_directives = %w[script-src]

  # Report violations without enforcing the policy until we're confident it
  # covers all legitimate sources in production.  Flip to false to enforce.
  config.content_security_policy_report_only = true
end
