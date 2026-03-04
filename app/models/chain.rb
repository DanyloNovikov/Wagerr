# frozen_string_literal: true

# == Schema Information
#
# Table name: chains
#
#  id                       :bigint           not null, primary key
#  active                   :boolean          default(FALSE), not null
#  chain_id                 :string           not null
#  escrow_contract_address  :string
#  explorer_url             :string
#  name                     :string           not null
#  network                  :string           not null
#  oracle_wallet_address    :string
#  rpc_url                  :string           not null
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#
class Chain < ApplicationRecord
  STARKNET_ADDRESS_RE = /\A0x[0-9a-fA-F]{1,64}\z/
  URL_RE = /\Ahttps?:\/\/[\w.\-]+(:\d+)?(\/[\w.\-\/]*)?\z/

  validates :name, presence: true
  validates :network, presence: true, uniqueness: true,
    inclusion: { in: %w[mainnet sepolia] }
  validates :chain_id, presence: true
  validates :rpc_url, presence: true,
    format: { with: URL_RE, message: "must be a valid HTTP/HTTPS URL" }
  validates :escrow_contract_address,
    format: { with: STARKNET_ADDRESS_RE, message: "must be a valid Starknet address" },
    allow_blank: true
  validates :oracle_wallet_address,
    format: { with: STARKNET_ADDRESS_RE, message: "must be a valid Starknet address" },
    allow_blank: true

  validate :only_one_active_chain

  scope :active, -> { where(active: true) }

  def self.current
    return nil unless table_exists?

    active.first || find_by(network: ENV.fetch("STARKNET_NETWORK", "sepolia"))
  rescue ActiveRecord::StatementInvalid
    nil
  end

  def self.current_network
    current&.network || ENV.fetch("STARKNET_NETWORK", "sepolia")
  end

  def self.current_chain_id
    current&.chain_id || (current_network == "mainnet" ? "SN_MAIN" : "SN_SEPOLIA")
  end

  def self.current_rpc_url
    current&.rpc_url || ENV.fetch("STARKNET_RPC_URL", nil)
  end

  def self.current_escrow_contract_address
    current&.escrow_contract_address || ENV.fetch("ESCROW_CONTRACT_ADDRESS", nil)
  end

  def self.current_oracle_wallet_address
    current&.oracle_wallet_address || ENV.fetch("ORACLE_WALLET_ADDRESS", nil)
  end

  private

  def only_one_active_chain
    return unless active?

    existing = Chain.where(active: true)
    existing = existing.where.not(id: id) if persisted?

    if existing.exists?
      errors.add(:active, "cannot have multiple active chains. Deactivate #{existing.first.name} first.")
    end
  end
end
