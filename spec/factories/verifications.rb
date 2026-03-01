# frozen_string_literal: true

FactoryBot.define do
  factory :verification do
    match
    status { "pending" }
    confidence_score { 100.0 }
    winner_detected { "Player1" }
    source { "game_api" }
  end
end
