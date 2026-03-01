# frozen_string_literal: true

class Oracle::Signer
  # MVP: Placeholder signer.
  # In production, this will use an HSM or KMS to sign with the oracle's Starknet private key.
  def initialize(payload:)
    @payload = payload
  end

  def call
    message = @payload.to_json
    digest = OpenSSL::Digest::SHA256.hexdigest(message)
    { signature: "0x#{digest}", payload: @payload }
  end
end
