# frozen_string_literal: true

FactoryBot.define do
  factory :game do
    sequence(:name) { |n| "Game #{n}" }
    sequence(:slug) { |n| "game-#{n}" }
    active { true }
    min_players { 2 }
    max_players { 2 }
    api_type { "chess_com" }
    provider { association :provider, provider_type: "chess_com" }
  end
end
