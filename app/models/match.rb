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
#  invite_code       :string
#  metadata          :json
#  private           :boolean          default(FALSE), not null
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

  before_create :generate_slug

  scope :open_lobby, -> {
    where(status: "waiting", private: false)
      .where("EXISTS (SELECT 1 FROM match_players WHERE match_players.match_id = matches.id AND match_players.role = 'creator' AND match_players.deposited = TRUE)")
      .order(created_at: :desc)
  }

  after_create :set_contract_match_id

  def self.reserve_id
    ActiveRecord::Base.connection.select_value("SELECT nextval('matches_id_seq')")
  end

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
    creator_mp&.user
  end

  def challenger
    challenger_mp&.user
  end

  def full?
    match_players.size >= game.max_players
  end

  def currency
    token&.code
  end

  def wager_display
    TokenAmountFormatter.display(wager_amount_wei, decimals: token&.decimals || 18, symbol: token&.symbol || "TOKEN")
  end

  def broadcast_match_content
    broadcast_replace_to(
      "match_#{id}",
      target: "match_content",
      partial: "matches/match_content",
      locals: { match: Match.includes(:game, :token, :winner, :verifications, match_players: :user).find(id) }
    )
  end

  def enqueue_refund_if_deposited
    return unless match_players.where(deposited: true).exists?

    OracleRefundJob.perform_later(id)
  end

  def token_contract_address
    token&.contract_address
  end

  def creator_mp
    @creator_mp ||= match_players.find_by(role: "creator")
  end

  def challenger_mp
    @challenger_mp ||= match_players.find_by(role: "challenger")
  end

  def both_deposited?
    match_players.where(deposited: true).count >= 2
  end

  def self.generate_unique_invite_code
    InviteCodeGenerator.generate_unique(self)
  end

  def generate_invite_code!
    update!(invite_code: self.class.generate_unique_invite_code)
  rescue ActiveRecord::RecordNotUnique
    retry
  end

  def invite_path
    Rails.application.routes.url_helpers.match_invite_path(code: invite_code) if invite_code.present?
  end

  def to_param
    slug || id.to_s
  end

  private

  def generate_slug
    wager = TokenAmountFormatter.display(wager_amount_wei, decimals: token&.decimals || 18, symbol: "").strip.tr(".", "-")
    base = [game&.slug, "#{wager}-#{token&.code&.downcase}"].compact.join("-")
    hex = SecureRandom.hex(4)
    self.slug = "#{base}-#{hex}"
  end

  def set_contract_match_id
    update_column(:contract_match_id, id.to_s) if contract_match_id.blank?
  end
end
