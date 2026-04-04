# frozen_string_literal: true

require "open3"

class Starknet::TransactionSender
  class TransactionError < StandardError; end

  def initialize
    @rpc_url = Chain.current_rpc_url
    @escrow_address = Chain.current_escrow_contract_address
    @private_key = Rails.application.credentials.dig(:starknet, :oracle_private_key)

    raise TransactionError, "No RPC URL configured" unless @rpc_url
    raise TransactionError, "No escrow contract address configured" unless @escrow_address
    raise TransactionError, "No oracle private key configured" unless @private_key
    raise TransactionError, "starkli not found at #{Starknet::Constants::STARKLI_PATH}" unless File.exist?(Starknet::Constants::STARKLI_PATH)
    raise TransactionError, "Account file not found at #{Starknet::Constants::ACCOUNT_PATH}" unless File.exist?(Starknet::Constants::ACCOUNT_PATH)

    Starknet::Validations.validate_url!(@rpc_url, "rpc_url", error_class: TransactionError)
    Starknet::Validations.validate_address!(@escrow_address, "escrow_contract_address", error_class: TransactionError)
  end

  def settle_match(match_id:, winner_address:)
    Starknet::Validations.validate_address!(winner_address, "winner_address", error_class: TransactionError)

    invoke("settle", [ match_id.to_s, winner_address ])
  end

  def settle_draw_match(match_id:, player_addresses:)
    player_addresses.each { |addr| Starknet::Validations.validate_address!(addr, "player_address", error_class: TransactionError) }

    calldata = [ match_id.to_s, player_addresses.length.to_s, *player_addresses ]
    invoke("settle_draw", calldata)
  end

  def refund_match(match_id:, player_addresses:)
    player_addresses.each { |addr| Starknet::Validations.validate_address!(addr, "player_address", error_class: TransactionError) }

    # Cairo Span<ContractAddress> serialization: length followed by elements
    calldata = [ match_id.to_s, player_addresses.length.to_s, *player_addresses ]
    invoke("refund", calldata)
  end

  private

  def invoke(function, calldata)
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

    env_vars = { "STARKNET_PRIVATE_KEY" => @private_key }
    stdout, stderr, status = Open3.capture3(env_vars, *cmd)

    Rails.logger.info("[Starknet] stdout: #{stdout.strip}") if stdout.present?
    Rails.logger.info("[Starknet] stderr: #{stderr.strip}") if stderr.present?

    unless status.success?
      Rails.logger.error("[Starknet] starkli invoke failed: #{stderr}")
      raise TransactionError, "starkli invoke failed: #{stderr.truncate(500)}"
    end

    # starkli may output tx hash in stdout or stderr
    combined = "#{stdout}\n#{stderr}"
    tx_hash = combined.match(/(?:Invoke transaction|Transaction hash|0x[0-9a-f]{50,})/i)
    tx_hash = combined.scan(/0x[0-9a-f]{50,}/i).last
    Rails.logger.info("[Starknet] Transaction submitted: #{tx_hash}")

    tx_hash
  end
end
