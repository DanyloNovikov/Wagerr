# frozen_string_literal: true

require "open3"

class Starknet::TokenTransfer
  class TransferError < StandardError; end

  STARKLI_PATH = File.expand_path("~/.starkli/bin/starkli")
  ACCOUNT_PATH = File.expand_path("~/.starkli-wallets/deployer/account.json")
  STARKNET_ADDRESS_RE = /\A0x[0-9a-fA-F]{1,64}\z/
  URL_RE = /\Ahttps?:\/\/[\w.\-]+(:\d+)?(\/[\w.\-\/]*)?\z/

  def initialize
    @rpc_url = Chain.current_rpc_url
    raise TransferError, "No RPC URL configured" unless @rpc_url
    raise TransferError, "starkli not found at #{STARKLI_PATH}" unless File.exist?(STARKLI_PATH)
    raise TransferError, "Account file not found at #{ACCOUNT_PATH}" unless File.exist?(ACCOUNT_PATH)

    validate_url!(@rpc_url, "rpc_url")
  end

  # Transfer tokens from the oracle/treasury wallet to a recipient
  def transfer(token_address:, recipient:, amount_wei:)
    validate_address!(token_address, "token_address")
    validate_address!(recipient, "recipient")

    amount = to_u256(amount_wei)
    keystore_password = Rails.application.credentials.dig(:oracle, :keystore_password) || ""

    cmd = [
      STARKLI_PATH, "invoke",
      token_address,
      "transfer",
      recipient,
      amount[:low], amount[:high],
      "--account", ACCOUNT_PATH,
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

  private

  def validate_address!(addr, name)
    return if STARKNET_ADDRESS_RE.match?(addr.to_s)

    raise TransferError, "Invalid Starknet address for #{name}: #{addr.inspect}"
  end

  def validate_url!(url, name)
    return if URL_RE.match?(url.to_s)

    raise TransferError, "Invalid URL for #{name}: #{url.inspect}"
  end

  def to_u256(value)
    bn = value.to_i
    low = bn & ((1 << 128) - 1)
    high = bn >> 128
    { low: "0x#{low.to_s(16)}", high: "0x#{high.to_s(16)}" }
  end
end
