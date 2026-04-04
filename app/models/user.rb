# frozen_string_literal: true

# == Schema Information
#
# Table name: users
#
#  id                :bigint           not null, primary key
#  ban_reason        :string
#  banned            :boolean          default(FALSE)
#  matches_drawn     :integer          default(0)
#  matches_lost      :integer          default(0)
#  matches_won       :integer          default(0)
#  nickname          :string
#  nonce             :string           not null
#  starknet_address  :string           not null
#  total_wagered_wei :string           default("0")
#  total_won_wei     :string           default("0")
#  trust_score       :decimal(5, 2)    default(100.0), not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#
class User < ApplicationRecord
  include StarknetAddressable

  has_many :match_players, dependent: :destroy
  has_many :matches, through: :match_players
  has_many :user_game_settings, dependent: :destroy
  has_many :support_tickets, class_name: "Support::Ticket", dependent: :destroy


  validates :nonce, presence: true
  validates :nickname, length: { in: 2..30 }, allow_blank: true
  validates :trust_score, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }

  before_validation :generate_nonce, on: :create

  scope :active, -> { where(banned: false) }

  def regenerate_nonce!
    update!(nonce: SecureRandom.hex(32))
  end

  def nonce_message
    # Must fit in a felt252 (max 31 ASCII chars) for Starknet wallet signing.
    # Hash the full nonce to preserve 256-bit entropy within the felt252 constraint.
    "w:" + Digest::SHA256.hexdigest(nonce)[0, 28]
  end

  def admin?
    admin_addresses = Rails.application.credentials.dig(:admin, :addresses) || []
    admin_addresses.include?(starknet_address)
  end

  def can_create_match?
    !banned? && trust_score >= 30
  end

  def display_name
    nickname.presence || abbreviated_address
  end

  def abbreviated_address
    "#{starknet_address[0..5]}...#{starknet_address[-4..]}"
  end

  private

  def generate_nonce
    self.nonce ||= SecureRandom.hex(32)
  end
end
