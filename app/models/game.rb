# frozen_string_literal: true

# == Schema Information
#
# Table name: games
#
#  id                    :bigint           not null, primary key
#  active                :boolean          default(TRUE)
#  api_identifier_hint   :string
#  api_identifier_label  :string
#  api_type              :string
#  max_players           :integer          default(2)
#  min_players           :integer          default(2)
#  name                  :string           not null
#  position              :integer          default(0), not null
#  rules                 :text
#  slug                  :string           not null
#  verification_prompt   :text
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  provider_id           :bigint
#
class Game < ApplicationRecord
  belongs_to :provider, optional: true
  has_many :matches, dependent: :restrict_with_error

  validates :name, presence: true, uniqueness: true
  validates :slug, presence: true, uniqueness: true,
    format: { with: /\A[a-z0-9-]+\z/, message: "must contain only lowercase letters, numbers, and hyphens" }
  validates :min_players, :max_players, numericality: { greater_than: 0 }
  validate :min_not_greater_than_max

  before_validation :generate_slug, on: :create

  scope :active, -> { where(active: true) }

  def to_param
    slug
  end

  private

  def generate_slug
    self.slug ||= name&.parameterize
  end

  def min_not_greater_than_max
    return unless min_players && max_players
    errors.add(:min_players, "cannot be greater than max_players") if min_players > max_players
  end
end
