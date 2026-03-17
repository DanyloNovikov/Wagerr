# frozen_string_literal: true

# == Schema Information
#
# Table name: tokens
#
#  id               :bigint           not null, primary key
#  active           :boolean          default(TRUE), not null
#  code             :string           not null
#  coingecko_id     :string
#  contract_address :string           not null
#  decimals         :integer          default(18), not null
#  logo_url         :string
#  name             :string           not null
#  position         :integer          default(0), not null
#  symbol           :string           not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  chain_id         :bigint           not null
#
# Indexes
#
#  index_tokens_on_chain_id_and_active            (chain_id, active)
#  index_tokens_on_chain_id_and_code              (chain_id, code) UNIQUE
#  index_tokens_on_chain_id_and_contract_address  (chain_id, contract_address) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (chain_id => chains.id) ON DELETE => cascade
#
class Token < ApplicationRecord
  belongs_to :chain
  has_many :matches, dependent: :restrict_with_error

  validates :code, presence: true, uniqueness: { scope: :chain_id }
  validates :name, presence: true
  validates :symbol, presence: true
  validates :decimals, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :contract_address, presence: true, uniqueness: { scope: :chain_id },
    format: { with: Starknet::Constants::STARKNET_ADDRESS_RE, message: "must be a valid Starknet address" }
  validates :logo_url, format: { with: /\Ahttps?:\/\/.+\z/i, message: "must be an http/https URL" }, allow_blank: true

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(position: :asc, code: :asc) }

  before_validation :downcase_contract_address

  def self.available
    where(chain: Chain.current, active: true).ordered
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
