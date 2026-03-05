# frozen_string_literal: true

FactoryBot.define do
  factory :support_ticket, class: "Support::Ticket" do
    user
    sequence(:subject) { |n| "Support request #{n}" }
    status { "open" }

    trait :in_progress do
      status { "in_progress" }
    end

    trait :resolved do
      status { "resolved" }
    end

    trait :closed do
      status { "closed" }
    end

    trait :with_match do
      match
    end
  end
end
