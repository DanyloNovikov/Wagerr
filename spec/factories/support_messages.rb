# frozen_string_literal: true

FactoryBot.define do
  factory :support_message, class: "Support::Message" do
    ticket factory: %i[support_ticket]
    body { "This is a support message body." }

    # sender defaults to a User
    sender factory: %i[user]

    trait :from_admin do
      sender factory: %i[admin_user]
    end
  end
end
