# frozen_string_literal: true

require "open3"

class Starknet::TransactionSender
  class TransactionError < StandardError; end

  def initialize
    @rpc_url = Chain.current_rpc_url
    @escrow_address = Chain.current_escrow_contract_address

    raise TransactionError, "No RPC URL configured" unless @rpc_url
    raise TransactionError, "No escrow contract address configured" unless @escrow_address
    raise TransactionError, "starkli not found at #{Starknet::Constants::STARKLI_PATH}" unless File.exist?(Starknet::Constants::STARKLI_PATH)
    raise TransactionError, "Account file not found at #{Starknet::Constants::ACCOUNT_PATH}" unless File.exist?(Starknet::Constants::ACCOUNT_PATH)

    Starknet::Validations.validate_url!(@rpc_url, "rpc_url", error_class: TransactionError)
    Starknet::Validations.validate_address!(@escrow_address, "escrow_contract_address", error_class: TransactionError)
  end

  def settle_match(match_id:, winner_address:)
    Starknet::Validations.validate_address!(winner_address, "winner_address", error_class: TransactionError)

    invoke("settle", [ match_id.to_s, winner_address ])
  end

  def refund_match(match_id:)
    invoke("refund", [ match_id.to_s ])
  end

  private

  def invoke(function, calldata)
    keystore_password = Rails.application.credentials.dig(:oracle, :keystore_password) || ""

    cmd = [
      Starknet::Constants::STARKLI_PATH, "invoke",
      @escrow_address,
      function,
      *calldata,
      "--account", Starknet::Constants::ACCOUNT_PATH,
      "--rpc", @rpc_url,
      "--watch"
    ]

    Rails.logger.info("[Starknet] Invoking: #{function} with calldata #{calldata}")

    stdout, stderr, status = Open3.capture3(
      { "STARKNET_KEYSTORE_PASSWORD" => keystore_password },
      *cmd
    )

    unless status.success?
      Rails.logger.error("[Starknet] starkli invoke failed: #{stderr}")
      raise TransactionError, "starkli invoke failed: #{stderr.truncate(500)}"
    end

    tx_hash = stdout.strip.match(/0x[0-9a-f]+/i)&.to_s
    Rails.logger.info("[Starknet] Transaction submitted: #{tx_hash}")

    tx_hash
  end
end
