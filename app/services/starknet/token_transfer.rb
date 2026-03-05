# frozen_string_literal: true

require "open3"

class Starknet::TokenTransfer
  class TransferError < StandardError; end

  def initialize
    @rpc_url = Chain.current_rpc_url
    raise TransferError, "No RPC URL configured" unless @rpc_url
    raise TransferError, "starkli not found at #{Starknet::Constants::STARKLI_PATH}" unless File.exist?(Starknet::Constants::STARKLI_PATH)
    raise TransferError, "Account file not found at #{Starknet::Constants::ACCOUNT_PATH}" unless File.exist?(Starknet::Constants::ACCOUNT_PATH)

    Starknet::Validations.validate_url!(@rpc_url, "rpc_url", error_class: TransferError)
  end

  # Transfer tokens from the oracle/treasury wallet to a recipient
  def transfer(token_address:, recipient:, amount_wei:)
    Starknet::Validations.validate_address!(token_address, "token_address", error_class: TransferError)
    Starknet::Validations.validate_address!(recipient, "recipient", error_class: TransferError)

    amount = Starknet::U256.from_integer(amount_wei)
    keystore_password = Rails.application.credentials.dig(:oracle, :keystore_password) || ""

    cmd = [
      Starknet::Constants::STARKLI_PATH, "invoke",
      token_address,
      "transfer",
      recipient,
      amount[:low], amount[:high],
      "--account", Starknet::Constants::ACCOUNT_PATH,
      "--rpc", @rpc_url,
      "--watch"
    ]

    Rails.logger.info("[Starknet::TokenTransfer] Transferring #{amount_wei} wei of #{token_address} to #{recipient}")

    stdout, stderr, status = Open3.capture3(
      { "STARKNET_KEYSTORE_PASSWORD" => keystore_password },
      *cmd
    )

    unless status.success?
      Rails.logger.error("[Starknet::TokenTransfer] Transfer failed: #{stderr}")
      raise TransferError, "Transfer failed: #{stderr.truncate(500)}"
    end

    tx_hash = stdout.strip.match(/0x[0-9a-f]+/i)&.to_s
    Rails.logger.info("[Starknet::TokenTransfer] Transaction submitted: #{tx_hash}")

    tx_hash
  end
end
