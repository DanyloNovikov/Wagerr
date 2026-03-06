# frozen_string_literal: true

# == Schema Information
#
# Table name: tokens
#
#  id               :bigint           not null, primary key
#  active           :boolean          default(TRUE), not null
#  code             :string           not null
#  contract_address :string           not null
#  decimals         :integer          default(18), not null
#  logo_url         :string
#  name             :string           not null
#  network          :string           default("all"), not null
#  position         :integer          default(0), not null
#  symbol           :string           not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#
class Token < ApplicationRecord
  has_many :matches, dependent: :restrict_with_error

  validates :code, presence: true, uniqueness: true
  validates :name, presence: true
  validates :symbol, presence: true
  validates :decimals, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :contract_address, presence: true, uniqueness: true,
    format: { with: Starknet::Constants::STARKNET_ADDRESS_RE, message: "must be a valid Starknet address" }
  validates :network, presence: true, inclusion: { in: %w[all mainnet sepolia] }
  validates :logo_url, format: { with: /\Ahttps?:\/\//i, message: "must be an http/https URL" }, allow_blank: true

  scope :active, -> { where(active: true) }
  scope :for_network, ->(network) {
    where(network: [ "all", network ])
  }
  scope :ordered, -> { order(position: :asc, code: :asc) }

  before_validation :downcase_contract_address

  def self.available
    active.for_network(current_network).ordered
  end

  def self.current_network
    Chain.current_network
  end

  def mainnet_only?
    network == "mainnet"
  end

  def to_currency_hash
    {
      name: name,
      symbol: symbol,
      decimals: decimals,
      contract_address: contract_address,
      icon: symbol[0],
      logo_url: logo_url
    }
  end

  private

  def downcase_contract_address
    self.contract_address = contract_address&.downcase
  end
end
