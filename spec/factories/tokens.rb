# frozen_string_literal: true

FactoryBot.define do
  factory :token do
    chain { Chain.current || association(:chain) }
    code { "STRK" }
    name { "Starknet Token" }
    symbol { "STRK" }
    decimals { 18 }
    contract_address { "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d" }
    logo_url { "https://assets.coingecko.com/coins/images/26433/standard/starknet.png" }
    active { true }
    position { 1 }

    initialize_with { Token.find_or_create_by(chain: chain, code: code) { |t| t.assign_attributes(attributes) } }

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
      contract_address { "0x0512feac6339ff7889822cb5aa2a86c848e9d392bb0e3e237c008674feed8343" }
      logo_url { "https://assets.coingecko.com/coins/images/6319/standard/usdc.png" }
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
