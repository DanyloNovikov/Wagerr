# frozen_string_literal: true

FactoryBot.define do
  factory :chain do
    name { "Starknet Sepolia" }
    network { "sepolia" }
    chain_id { "SN_SEPOLIA" }
    rpc_url { "https://starknet-sepolia.g.alchemy.com/starknet/version/rpc/v0_8/demo" }
    escrow_contract_address { "0x06b3c0ddd94263c33a9387e1fde62fe1dae01d962404e2d9c16ddf1fbbed8ed1" }
    oracle_wallet_address { "0x0329640ec430a9940ce780b217193708aab515c534ed1bc1442b5a2e9eaa300d" }
    explorer_url { "https://sepolia.voyager.online" }
    active { false }

    initialize_with { Chain.find_or_create_by(network: network) }

    trait :mainnet do
      name { "Starknet Mainnet" }
      network { "mainnet" }
      chain_id { "SN_MAIN" }
      rpc_url { "https://starknet-mainnet.g.alchemy.com/starknet/version/rpc/v0_8/demo" }
      explorer_url { "https://voyager.online" }
      escrow_contract_address { nil }
      oracle_wallet_address { nil }
    end

    trait :active do
      active { true }
    end
  end
end
