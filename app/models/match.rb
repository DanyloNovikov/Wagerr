# frozen_string_literal: true

# == Schema Information
#
# Table name: matches
#
#  id                :bigint           not null, primary key
#  chain_tx_hash     :string
#  commission_rate   :decimal(4, 2)    default(3.5)
#  completed_at      :datetime
#  contract_match_id :string
#  dispute_reason    :string
#  metadata          :json
#  started_at        :datetime
#  status            :string           default("waiting"), not null
#  wager_amount_wei  :string           not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  game_id           :integer          not null
#  token_id          :bigint
#  winner_id         :integer
#
class Match < ApplicationRecord
  include AASM
  include LobbyBroadcastable

  belongs_to :game
  belongs_to :token
  belongs_to :winner, class_name: "User", optional: true
  has_many :match_players, dependent: :destroy
  has_many :players, through: :match_players, source: :user
  has_many :verifications, dependent: :destroy

  validates :wager_amount_wei, presence: true, format: { with: /\A\d+\z/, message: "must be a numeric string" }
  validates :commission_rate, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }

  scope :open_lobby, -> {
    where(status: "waiting")
      .where(id: MatchPlayer.where(role: "creator", deposited: true).select(:match_id))
      .order(created_at: :desc)
  }

  after_create :set_contract_match_id

  aasm column: :status do
    state :waiting, initial: true
    state :pending_deposits
    state :matched
    state :pending_verification
    state :verified
    state :settled
    state :disputed
    state :cancelled

    event :join_match do
      transitions from: :waiting, to: :pending_deposits
    end

    event :confirm_funded do
      transitions from: :pending_deposits, to: :matched
      after { update!(started_at: Time.current) }
    end

    event :submit_result do
      transitions from: :matched, to: :pending_verification
    end

    event :verify do
      transitions from: :pending_verification, to: :verified
    end

    event :settle do
      transitions from: :verified, to: :settled
      after { update!(completed_at: Time.current) }
    end

    event :dispute do
      transitions from: :pending_verification, to: :disputed
    end

    event :resolve do
      transitions from: :disputed, to: :verified
    end

    event :forfeit do
      transitions from: [ :matched, :pending_verification ], to: :verified
    end

    event :cancel do
      transitions from: [ :waiting, :pending_deposits, :disputed ], to: :cancelled
      after { update!(completed_at: Time.current) }
    end
  end

  def creator
    match_players.find_by(role: "creator")&.user
  end

  def challenger
    match_players.find_by(role: "challenger")&.user
  end

  def full?
    match_players.count >= game.max_players
  end

  def currency
    token&.code
  end

  def wager_display
    decimals = token&.decimals || 18
    sym = token&.symbol || "TOKEN"
    raw = wager_amount_wei.to_i
    human = raw.to_f / (10**decimals)
    "#{human} #{sym}"
  end

  def token_contract_address
    token&.contract_address
  end

  def creator_mp
    match_players.find_by(role: "creator")
  end

  def challenger_mp
    match_players.find_by(role: "challenger")
  end

  def both_deposited?
    match_players.where(deposited: true).count >= 2
  end

  private

  def set_contract_match_id
    update_column(:contract_match_id, id.to_s) if contract_match_id.blank?
  end
end
