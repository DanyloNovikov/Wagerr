# frozen_string_literal: true

module ApiClients
  class StarknetRpc < Base
    class RpcError < StandardError; end

    def initialize(rpc_url: nil)
      @rpc_url = rpc_url || Chain.current_rpc_url
      raise RpcError, "No Starknet RPC URL configured" unless @rpc_url
    end

    def get_transaction_receipt(tx_hash)
      rpc_call("starknet_getTransactionReceipt", { transaction_hash: tx_hash })
    end

    def get_transaction_status(tx_hash)
      rpc_call("starknet_getTransactionStatus", { transaction_hash: tx_hash })
    end

    private

    def rpc_call(method, params)
      response = connection.post do |req|
        req.body = { jsonrpc: "2.0", id: 1, method: method, params: params }
      end

      result = response.body
      raise RpcError, "RPC error: #{result['error']}" if result["error"]

      result["result"]
    end

    def connection
      @connection ||= build_connection(@rpc_url)
    end
  end
end
