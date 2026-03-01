# frozen_string_literal: true

FactoryBot.define do
  factory :user do
    sequence(:starknet_address) { |n| "0x#{n.to_s(16).rjust(64, '0')}" }
    nonce { SecureRandom.hex(32) }
    trust_score { 100 }
    nickname { Faker::Internet.username(specifier: 3..20) }
    banned { false }
    matches_won { 0 }
    matches_lost { 0 }
    matches_drawn { 0 }

    trait :banned do
      banned { true }
    end

    trait :low_trust do
      trust_score { 20 }
    end
  end
end
