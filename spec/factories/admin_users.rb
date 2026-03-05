# frozen_string_literal: true

FactoryBot.define do
  factory :admin_user do
    sequence(:email) { |n| "admin#{n}@starkzeal.com" }
    password { "adminpassword123" }
    password_confirmation { "adminpassword123" }
  end
end
