# frozen_string_literal: true

FactoryBot.define do
  factory :provider do
    sequence(:name) { |n| "Provider #{n}" }
    sequence(:slug) { |n| "provider-#{n}" }
    provider_type { "chess_com" }
    base_url { "https://api.chess.com" }
    api_key { nil }
    active { true }

    trait :chess_com do
      provider_type { "chess_com" }
      base_url { "https://api.chess.com" }
    end

    trait :supercell do
      provider_type { "supercell" }
      base_url { "https://api.clashroyale.com/v1" }
      api_key { "test-api-key" }
    end
  end
end
