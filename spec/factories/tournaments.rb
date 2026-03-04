# frozen_string_literal: true

FactoryBot.define do
  factory :tournament do
    sequence(:title) { |n| "Tournament #{n}" }
    game
    token
    association :creator, factory: :user
    entry_fee_wei { "100000000000000000" }
    prize_pool_model { "per_match" }
    max_participants { 4 }
    total_rounds { 2 }
    commission_rate { 3.5 }
    status { "draft" }

    trait :registration do
      status { "registration" }
    end

    trait :locked do
      status { "locked" }
    end

    trait :in_progress do
      status { "in_progress" }
      started_at { Time.current }
      current_round { 1 }
    end

    trait :completed do
      status { "completed" }
      started_at { 1.hour.ago }
      completed_at { Time.current }
    end

    trait :private do
      private { true }
      sequence(:invite_code) { |n| "TOUR#{n.to_s.rjust(4, '0')}" }
    end

    trait :with_participants do
      transient do
        participant_count { 4 }
      end
      after(:create) do |tournament, evaluator|
        evaluator.participant_count.times do |i|
          create(:tournament_participant, tournament: tournament, seed: i + 1)
        end
      end
    end
  end

  factory :tournament_participant do
    tournament
    user
    sequence(:in_game_name) { |n| "Player#{n}" }
  end

  factory :tournament_match do
    tournament
    round_number { 1 }
    sequence(:slot_number) { |n| n }
  end
end
