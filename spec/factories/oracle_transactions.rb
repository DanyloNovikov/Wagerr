# frozen_string_literal: true

FactoryBot.define do
  factory :oracle_transaction do
    match
    action { "settle_winner" }
    status { "pending" }

    trait :signed do
      status { "signed" }
      signature { "0xabc123" }
    end

    trait :submitted do
      status { "submitted" }
      signature { "0xabc123" }
      tx_hash { "0x#{SecureRandom.hex(32)}" }
    end

    trait :confirmed do
      status { "confirmed" }
      signature { "0xabc123" }
      tx_hash { "0x#{SecureRandom.hex(32)}" }
    end

    trait :failed do
      status { "failed" }
      error_message { "Transaction reverted" }
    end

    trait :refund do
      action { "refund" }
    end

    trait :flag_dispute do
      action { "flag_dispute" }
    end
  end
end
