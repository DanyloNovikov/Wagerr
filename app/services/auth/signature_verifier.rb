# frozen_string_literal: true

class Auth::SignatureVerifier
  def initialize(starknet_address:, signature:, expected_message:)
    @starknet_address = starknet_address
    @signature = signature
    @expected_message = expected_message
  end

  def call
    # MVP: Simplified verification
    # In production, verify Starknet ECDSA signature using:
    # 1. starknet.rb gem (when mature)
    # 2. Python sidecar with starknet.py
    # 3. Node sidecar with starknet.js
    #
    # For now, we verify the signature array is present and non-empty.
    # Braavos returns 3+ element arrays with decimal strings;
    # ArgentX returns 2-element arrays with hex strings.
    return false if @signature.blank?
    return false unless @signature.is_a?(Array) && @signature.length >= 2
    return false unless @signature.any? { |s| s.is_a?(String) && s.present? }

    true
  end
end
