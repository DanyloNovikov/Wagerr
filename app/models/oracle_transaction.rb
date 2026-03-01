# frozen_string_literal: true

# == Schema Information
#
# Table name: oracle_transactions
#
#  id              :bigint           not null, primary key
#  action          :string           not null
#  error_message   :string
#  payload         :json
#  signature       :text
#  status          :string           default("pending"), not null
#  tx_hash         :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  match_id        :integer          not null
#  verification_id :integer
#
class OracleTransaction < ApplicationRecord
  belongs_to :match
  belongs_to :verification, optional: true

  validates :action, presence: true, inclusion: { in: %w[settle_winner refund flag_dispute] }
  validates :status, presence: true, inclusion: { in: %w[pending signed submitted confirmed failed] }
end
