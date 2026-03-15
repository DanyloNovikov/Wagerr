# frozen_string_literal: true

FactoryBot.define do
  factory :match_player do
    match
    user
    role { "creator" }
    in_game_name { Faker::Internet.username }

    trait :challenger do
      role { "challenger" }
    end

    trait :deposited do
      deposited { true }
    end
  end
end
