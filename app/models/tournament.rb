# frozen_string_literal: true

# == Schema Information
#
# Table name: tournaments
#
#  id                :bigint           not null, primary key
#  title             :string           not null
#  status            :string           default("draft"), not null
#  prize_pool_model  :string           not null
#  max_participants  :integer          not null
#  entry_fee_wei     :string           not null
#  prize_pool_wei    :string           default("0"), not null
#  commission_rate   :decimal(4, 2)    default(3.5)
#  current_round     :integer          default(0), not null
#  total_rounds      :integer          not null
#  invite_code       :string
#  private           :boolean          default(FALSE), not null
#  started_at        :datetime
#  completed_at      :datetime
#  game_id           :bigint           not null
#  token_id          :bigint           not null
#  creator_id        :bigint           not null
#  winner_id         :bigint
#  metadata          :jsonb
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#
class Tournament < ApplicationRecord
  include AASM
  include TournamentBroadcastable

  belongs_to :game
  belongs_to :token
  belongs_to :creator, class_name: "User"
  belongs_to :winner, class_name: "User", optional: true

  has_many :tournament_participants, dependent: :destroy
  has_many :tournament_matches, dependent: :destroy
  has_many :participants, through: :tournament_participants, source: :user

  validates :title, presence: true, length: { minimum: 2, maximum: 60 }
  validates :entry_fee_wei, presence: true, format: { with: /\A\d+\z/, message: "must be a numeric string" }
  validates :commission_rate, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }

  before_create :generate_slug

  scope :open_lobby, -> {
    where(status: "registration", private: false).order(created_at: :desc)
  }

  aasm column: :status do
    state :draft, initial: true
    state :registration
    state :locked
    state :in_progress
    state :completed
    state :cancelled

    event :open_registration do
      transitions from: :draft, to: :registration
    end

    event :lock_bracket do
      transitions from: :registration, to: :locked
    end

    event :start do
      transitions from: :locked, to: :in_progress
      after { update!(started_at: Time.current) }
    end

    event :complete do
      transitions from: :in_progress, to: :completed
      after { update!(completed_at: Time.current) }
    end

    event :cancel do
      transitions from: [ :draft, :registration, :locked ], to: :cancelled
      after { update!(completed_at: Time.current) }
    end
  end

  def full?
    tournament_participants.size >= max_participants
  end

  def participants_count
    tournament_participants.size
  end

  def entry_fee_display
    TokenAmountFormatter.display(entry_fee_wei, decimals: token&.decimals || 18, symbol: token&.symbol || "TOKEN")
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
    Rails.application.routes.url_helpers.tournament_invite_path(code: invite_code) if invite_code.present?
  end

  def to_param
    slug || id.to_s
  end

  private

  def generate_slug
    fee = TokenAmountFormatter.display(entry_fee_wei, decimals: token&.decimals || 18, symbol: "").strip.tr(".", "-")
    base = [game&.slug, title.parameterize, "#{fee}-#{token&.code&.downcase}"].compact.join("-")
    hex = SecureRandom.hex(4)
    self.slug = "#{base}-#{hex}"
  end
end
