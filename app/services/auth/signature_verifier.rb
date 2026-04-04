# frozen_string_literal: true

require "open3"

class Auth::SignatureVerifier
  # Starknet field elements are 252-bit values. Wallets return them in different formats:
  #   - ArgentX: hex strings like "0x1a2b3c..."
  #   - Braavos: sometimes decimal BigInt strings like "123456789..."
  # Both r and s components must be non-zero and fit within the field prime.
  #
  # On-chain verification uses SNIP-6: every Starknet account contract exposes
  # is_valid_signature(hash: felt252, signature: Array<felt252>) -> felt252
  # returning felt 'VALID' (0x56414c4944) on success.
  #
  # The message hash is computed by the frontend via account.hashMessage(typedData)
  # (starknet.js), which applies the correct SNIP-12 Pedersen hashing. We receive it
  # as a parameter to avoid reimplementing that algorithm in Ruby.

  VALID_FELT = "0x56414c4944"

  def initialize(starknet_address:, signature:, expected_message:, message_hash: nil)
    @starknet_address = starknet_address
    @signature        = signature
    @expected_message = expected_message
    @message_hash     = message_hash
  end

  def call
    return false unless valid_signature_array?
    return false unless r_and_s_components_valid?
    return true if Rails.env.test?

    verify_on_chain!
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
    candidates.any? { |r, s| Starknet::Validations.valid_felt?(r) && Starknet::Validations.valid_felt?(s) }
  end

  def candidate_pairs
    pairs = [ [ @signature[0], @signature[1] ] ]
    pairs << [ @signature[1], @signature[2] ] if @signature.length >= 3
    pairs
  end

  # Call is_valid_signature on the user's account contract via starkli.
  # Returns true or raises with a descriptive message on failure.
  def verify_on_chain!
    raise InvalidSignature, "message_hash is required for on-chain verification" if @message_hash.blank?
    raise InvalidSignature, "Invalid message_hash format" unless valid_felt_hex?(@message_hash)
    validate_message_hash_matches_nonce!

    Starknet::Validations.validate_address!(@starknet_address, "starknet_address", error_class: InvalidSignature)

    hash_hex     = normalize_hex(@message_hash)
    sig_hex      = sig_as_hex_array
    sig_len      = sig_hex.length.to_s

    # starkli call <contract> is_valid_signature <hash> <sig_len> <sig[0]> <sig[1]> ...
    cmd = [
      Starknet::Constants::STARKLI_PATH, "call",
      @starknet_address,
      "is_valid_signature",
      hash_hex, sig_len, *sig_hex,
      "--rpc", Chain.current_rpc_url,
      "--block", "latest"
    ]

    Rails.logger.info("[Auth::SignatureVerifier] starkli cmd: #{cmd.first(6).join(' ')} ... (#{sig_hex.length} sig elements)")

    stdout, stderr, status = Open3.capture3(*cmd)

    unless status.success?
      Rails.logger.error("[Auth::SignatureVerifier] starkli call failed: #{stderr.truncate(500)}")
      raise InvalidSignature, "On-chain verification failed"
    end

    # starkli prints hex felts one per line; first return value must equal VALID
    returned_felts = stdout.strip.scan(/0x[0-9a-fA-F]+/)
    Rails.logger.info("[Auth::SignatureVerifier] starkli stdout: #{stdout.strip.truncate(200)}, felts: #{returned_felts.inspect}")
    raise InvalidSignature, "Unexpected empty response from is_valid_signature" if returned_felts.empty?

    normalize_felt(returned_felts.first) == VALID_FELT.downcase
  end

  # Convert each signature component to a padded 0x hex string suitable for calldata.
  def sig_as_hex_array
    @signature.map { |component| normalize_hex(component) }
  end

  # Strip leading zeros from hex felt: "0x00056414c4944" → "0x56414c4944"
  def normalize_felt(hex)
    hex.downcase.sub(/\A0x0*/, "0x")
  end

  def normalize_hex(value)
    str = value.to_s
    return str if str.start_with?("0x")

    "0x" + str.to_i.to_s(16)
  end

  # Ensure the client-supplied message_hash matches the server's expected nonce.
  # The expected_message is the nonce_hash stored on the user record during nonce generation.
  # This prevents replay attacks where an attacker reuses a previously signed (hash, signature) pair.
  def validate_message_hash_matches_nonce!
    raise InvalidSignature, "expected_message is required" if @expected_message.blank?

    expected_normalized = normalize_felt(normalize_hex(@expected_message))
    supplied_normalized = normalize_felt(normalize_hex(@message_hash))

    unless expected_normalized == supplied_normalized
      raise InvalidSignature, "message_hash does not match expected nonce hash"
    end
  end

  def valid_felt_hex?(value)
    str = value.to_s
    str.match?(/\A0x[0-9a-fA-F]{1,64}\z/)
  end

  class InvalidSignature < StandardError; end
end
