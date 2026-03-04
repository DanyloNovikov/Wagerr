# frozen_string_literal: true

require "open3"

class Starknet::TransactionSender
  class TransactionError < StandardError; end

  STARKLI_PATH = File.expand_path("~/.starkli/bin/starkli")
  ACCOUNT_PATH = File.expand_path("~/.starkli-wallets/deployer/account.json")
  STARKNET_ADDRESS_RE = /\A0x[0-9a-fA-F]{1,64}\z/
  URL_RE = /\Ahttps?:\/\/[\w.\-]+(:\d+)?(\/[\w.\-\/]*)?\z/

  def initialize
    @rpc_url = Chain.current_rpc_url
    @escrow_address = Chain.current_escrow_contract_address

    raise TransactionError, "No RPC URL configured" unless @rpc_url
    raise TransactionError, "No escrow contract address configured" unless @escrow_address
    raise TransactionError, "starkli not found at #{STARKLI_PATH}" unless File.exist?(STARKLI_PATH)
    raise TransactionError, "Account file not found at #{ACCOUNT_PATH}" unless File.exist?(ACCOUNT_PATH)

    validate_url!(@rpc_url, "rpc_url")
    validate_address!(@escrow_address, "escrow_contract_address")
  end

  def settle_match(match_id:, winner_address:)
    validate_address!(winner_address, "winner_address")

    invoke("settle", [ match_id.to_s, winner_address ])
  end

  def refund_match(match_id:)
    invoke("refund", [ match_id.to_s ])
  end

  private

  def validate_address!(addr, name)
    return if STARKNET_ADDRESS_RE.match?(addr.to_s)

    raise TransactionError, "Invalid Starknet address for #{name}: #{addr.inspect}"
  end

  def validate_url!(url, name)
    return if URL_RE.match?(url.to_s)

    raise TransactionError, "Invalid URL for #{name}: #{url.inspect}"
  end

  def invoke(function, calldata)
    keystore_password = Rails.application.credentials.dig(:oracle, :keystore_password) || ""

    cmd = [
      STARKLI_PATH, "invoke",
      @escrow_address,
      function,
      *calldata,
      "--account", ACCOUNT_PATH,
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
