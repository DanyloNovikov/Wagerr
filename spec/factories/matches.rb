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

    trait :pending_deposits do
      status { "pending_deposits" }
    end

    trait :pending_verification do
      status { "pending_verification" }
      started_at { Time.current }
    end

    trait :verified do
      status { "verified" }
      started_at { 10.minutes.ago }
    end

    trait :settled do
      status { "settled" }
      started_at { 10.minutes.ago }
      completed_at { Time.current }
    end

    trait :cancelled do
      status { "cancelled" }
      completed_at { Time.current }
    end

    trait :disputed do
      status { "disputed" }
      started_at { 10.minutes.ago }
    end

    trait :private do
      private { true }
      sequence(:invite_code) { |n| "PRIV#{n.to_s.rjust(4, '0')}" }
    end

    trait :with_creator do
      transient do
        creator_user { association :user }
      end
      after(:create) do |match, evaluator|
        create(:match_player, match: match, user: evaluator.creator_user, role: "creator", deposited: true)
      end
    end

    trait :with_players do
      transient do
        creator_user { association :user }
        challenger_user { association :user }
      end
      after(:create) do |match, evaluator|
        create(:match_player, match: match, user: evaluator.creator_user, role: "creator", deposited: true)
        create(:match_player, :challenger, :deposited, match: match, user: evaluator.challenger_user)
      end
    end
  end
end
