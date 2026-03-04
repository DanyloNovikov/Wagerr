# frozen_string_literal: true

class Auth::SignatureVerifier
  # Starknet field elements are 252-bit values. Wallets return them in different formats:
  #   - ArgentX: hex strings like "0x1a2b3c..."
  #   - Braavos: sometimes decimal BigInt strings like "123456789..."
  # Both r and s components must be non-zero and fit within the field prime.
  FELT_HEX_RE = /\A0x0*[0-9a-f]{1,63}\z/i
  FELT_DECIMAL_RE = /\A[1-9]\d{0,76}\z/ # max 252-bit decimal is ~77 digits

  def initialize(starknet_address:, signature:, expected_message:)
    @starknet_address = starknet_address
    @signature = signature
    @expected_message = expected_message
  end

  def call
    # In production this MUST be replaced with real on-chain or cryptographic verification:
    #   1. starknet.rb gem (when mature enough for production use)
    #   2. Python sidecar calling starknet.py verify_message
    #   3. Node sidecar calling starknet.js ec.verify
    # Until that is wired up, any production deployment is insecure — guard explicitly.
    raise NotImplementedError, "Starknet signature verification is not implemented for production. " \
                               "Wire up a real verifier before deploying." if Rails.env.production?

    return false unless valid_signature_array?
    return false unless r_and_s_components_valid?

    true
  end

  private

  def valid_signature_array?
    @signature.is_a?(Array) && @signature.length >= 2
  end

  # Extract r/s from either ArgentX [r, s] or Braavos [sig_type, r, s, ...] layout.
  # We check the first two elements; if the first is not a valid felt it may be a Braavos
  # sig_type integer, so we also try elements at index 1 and 2.
  def r_and_s_components_valid?
    candidates = candidate_pairs
    candidates.any? { |r, s| valid_felt?(r) && valid_felt?(s) }
  end

  def candidate_pairs
    pairs = [ [ @signature[0], @signature[1] ] ]
    pairs << [ @signature[1], @signature[2] ] if @signature.length >= 3
    pairs
  end

  def valid_felt?(value)
    return false unless value.is_a?(String) && value.present?
    return false if value == "0" || value == "0x0" || value.match?(/\A0x0+\z/)

    value.match?(FELT_HEX_RE) || value.match?(FELT_DECIMAL_RE)
  end
end
