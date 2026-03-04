# frozen_string_literal: true

require "open3"

class Starknet::ContractReader
  class ReadError < StandardError; end

  STARKLI_PATH = File.expand_path("~/.starkli/bin/starkli")
  STARKNET_ADDRESS_RE = /\A0x[0-9a-fA-F]{1,64}\z/
  URL_RE = /\Ahttps?:\/\/[\w.\-]+(:\d+)?(\/[\w.\-\/]*)?\z/

  def initialize
    @rpc_url = Chain.current_rpc_url
    raise ReadError, "No RPC URL configured" unless @rpc_url
    raise ReadError, "starkli not found at #{STARKLI_PATH}" unless File.exist?(STARKLI_PATH)

    validate_url!(@rpc_url, "rpc_url")
  end

  # Returns raw u256 (BigInteger) balance of a wallet for a given token
  def token_balance_of(token_address, wallet_address)
    validate_address!(token_address, "token_address")
    validate_address!(wallet_address, "wallet_address")

    result = call_function(token_address, "balance_of", [ wallet_address ])
    parse_u256(result)
  end

  # Balance of the escrow contract for a given token
  def escrow_balance(token_address)
    escrow = Chain.current_escrow_contract_address
    raise ReadError, "No escrow contract address configured" unless escrow

    validate_address!(escrow, "escrow_contract_address")
    token_balance_of(token_address, escrow)
  end

  # Balance of the oracle/treasury wallet for a given token
  def oracle_wallet_balance(token_address)
    oracle = Chain.current_oracle_wallet_address
    raise ReadError, "No oracle wallet address configured" unless oracle

    validate_address!(oracle, "oracle_wallet_address")
    token_balance_of(token_address, oracle)
  end

  private

  def validate_address!(addr, name)
    return if STARKNET_ADDRESS_RE.match?(addr.to_s)

    raise ReadError, "Invalid Starknet address for #{name}: #{addr.inspect}"
  end

  def validate_url!(url, name)
    return if URL_RE.match?(url.to_s)

    raise ReadError, "Invalid URL for #{name}: #{url.inspect}"
  end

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
