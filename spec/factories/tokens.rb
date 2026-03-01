# frozen_string_literal: true

FactoryBot.define do
  factory :token do
    code { "STRK" }
    name { "Starknet Token" }
    symbol { "STRK" }
    decimals { 18 }
    contract_address { "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d" }
    logo_url { "https://assets.coingecko.com/coins/images/26433/standard/starknet.png" }
    active { true }
    network { "all" }
    position { 1 }

    initialize_with { Token.find_or_create_by(code: code) }

    trait :eth do
      code { "ETH" }
      name { "Ether" }
      symbol { "ETH" }
      decimals { 18 }
      contract_address { "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }
      logo_url { "https://assets.coingecko.com/coins/images/279/standard/ethereum.png" }
      position { 2 }
    end

    trait :usdc do
      code { "USDC" }
      name { "USD Coin" }
      symbol { "USDC" }
      decimals { 6 }
      contract_address { "0x053c91253bc9682c04929ca02ed00b3e423f6710d2ee7e0d5ebb06f3ecf368a8" }
      logo_url { "https://assets.coingecko.com/coins/images/6319/standard/usdc.png" }
      network { "mainnet" }
      position { 3 }
    end

    trait :inactive do
      code { "DAI" }
      name { "Dai" }
      symbol { "DAI" }
      contract_address { "0x0000000000000000000000000000000000000000000000000000000000000001" }
      active { false }
    end
  end
end
