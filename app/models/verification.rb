# frozen_string_literal: true

# == Schema Information
#
# Table name: verifications
#
#  id               :bigint           not null, primary key
#  confidence_score :decimal(5, 2)
#  error_message    :string
#  raw_ai_response  :text
#  source           :string
#  status           :string           default("pending"), not null
#  verified_at      :datetime
#  winner_detected  :string
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  match_id         :integer          not null
#  winner_user_id   :integer
#
class Verification < ApplicationRecord
  belongs_to :match
  belongs_to :winner_user, class_name: "User", optional: true

  validates :status, presence: true, inclusion: { in: %w[pending processing confirmed rejected error draw] }
  validates :confidence_score, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }, allow_nil: true
end
