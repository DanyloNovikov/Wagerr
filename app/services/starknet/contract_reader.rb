# frozen_string_literal: true

require "open3"

class Starknet::ContractReader
  class ReadError < StandardError; end

  def initialize
    @rpc_url = Chain.current_rpc_url
    raise ReadError, "No RPC URL configured" unless @rpc_url
    raise ReadError, "starkli not found at #{Starknet::Constants::STARKLI_PATH}" unless File.exist?(Starknet::Constants::STARKLI_PATH)

    Starknet::Validations.validate_url!(@rpc_url, "rpc_url", error_class: ReadError)
  end

  # Returns raw u256 (BigInteger) balance of a wallet for a given token
  def token_balance_of(token_address, wallet_address)
    Starknet::Validations.validate_address!(token_address, "token_address", error_class: ReadError)
    Starknet::Validations.validate_address!(wallet_address, "wallet_address", error_class: ReadError)

    result = call_function(token_address, "balance_of", [ wallet_address ])
    Starknet::U256.parse(result)
  end

  # Balance of the escrow contract for a given token
  def escrow_balance(token_address)
    escrow = Chain.current_escrow_contract_address
    raise ReadError, "No escrow contract address configured" unless escrow

    Starknet::Validations.validate_address!(escrow, "escrow_contract_address", error_class: ReadError)
    token_balance_of(token_address, escrow)
  end

  # Balance of the oracle/treasury wallet for a given token
  def oracle_wallet_balance(token_address)
    oracle = Chain.current_oracle_wallet_address
    raise ReadError, "No oracle wallet address configured" unless oracle

    Starknet::Validations.validate_address!(oracle, "oracle_wallet_address", error_class: ReadError)
    token_balance_of(token_address, oracle)
  end

  # Read commission_bps from the escrow contract (returns integer 0..2000)
  def commission_bps
    escrow = Chain.current_escrow_contract_address
    raise ReadError, "No escrow contract address configured" unless escrow

    Starknet::Validations.validate_address!(escrow, "escrow_contract_address", error_class: ReadError)
    result = call_function(escrow, "get_commission_bps", [])
    result.first.to_i(16)
  end

  private

  def call_function(contract_address, function, calldata = [])
    cmd = [
      Starknet::Constants::STARKLI_PATH, "call",
      contract_address,
      function,
      *calldata,
      "--rpc", @rpc_url,
      "--block", "latest"
    ]

    stdout, stderr, status = Open3.capture3(*cmd)

    unless status.success?
      Rails.logger.error("[Starknet::ContractReader] starkli call failed: #{stderr}")
      raise ReadError, "starkli call failed: #{stderr.truncate(500)}"
    end

    stdout.strip.scan(/0x[0-9a-fA-F]+/)
  end
end
