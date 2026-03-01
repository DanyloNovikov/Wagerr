# frozen_string_literal: true

FactoryBot.define do
  factory :match do
    game
    token
    wager_amount_wei { "100000000000000000" }
    commission_rate { 3.5 }
    status { "waiting" }
    trait :matched do
      status { "matched" }
      started_at { Time.current }
    end

    trait :pending_verification do
      status { "pending_verification" }
      started_at { Time.current }
    end
  end
end
