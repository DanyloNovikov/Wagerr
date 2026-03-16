# frozen_string_literal: true

FactoryBot.define do
  factory :feature_flag do
    sequence(:key) { |n| "feature_#{n}" }
    enabled { true }

    trait :disabled do
      enabled { false }
    end

    trait :match do
      key { FeatureFlag::MATCH }
    end

    trait :tournament do
      key { FeatureFlag::TOURNAMENT }
    end
  end
end
