# frozen_string_literal: true

FactoryBot.define do
  factory :admin_user do
    sequence(:email) { |n| "admin#{n}@starkzeal.com" }
    password { "adminpassword123" }
    password_confirmation { "adminpassword123" }
    role { :support }

    trait :super_admin do
      role { :super_admin }
    end

    trait :support do
      role { :support }
    end
  end
end
