# frozen_string_literal: true

require "open3"

class Starknet::ContractReader
  class ReadError < StandardError; end

  STARKLI_PATH = File.expand_path("~/.starkli/bin/starkli")

  def initialize
    @rpc_url = Chain.current_rpc_url
    raise ReadError, "No RPC URL configured" unless @rpc_url
    raise ReadError, "starkli not found at #{STARKLI_PATH}" unless File.exist?(STARKLI_PATH)
  end

  # Returns raw u256 (BigInteger) balance of a wallet for a given token
  def token_balance_of(token_address, wallet_address)
    result = call_function(token_address, "balance_of", [ wallet_address ])
    parse_u256(result)
  end

  # Balance of the escrow contract for a given token
  def escrow_balance(token_address)
    escrow = Chain.current_escrow_contract_address
    raise ReadError, "No escrow contract address configured" unless escrow

    token_balance_of(token_address, escrow)
  end

  # Balance of the oracle/treasury wallet for a given token
  def oracle_wallet_balance(token_address)
    oracle = Chain.current_oracle_wallet_address
    raise ReadError, "No oracle wallet address configured" unless oracle

    token_balance_of(token_address, oracle)
  end

  private

  def call_function(contract_address, function, calldata = [])
    cmd = [
      STARKLI_PATH, "call",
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

  def parse_u256(felts)
    return 0 if felts.empty?

    low = felts[0].to_i(16)
    high = (felts[1] || "0x0").to_i(16)
    low + (high << 128)
  end
end
