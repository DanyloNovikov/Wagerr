# frozen_string_literal: true

# == Schema Information
#
# Table name: providers
#
#  id            :bigint           not null, primary key
#  active        :boolean          default(TRUE), not null
#  api_key       :string
#  base_url      :string           not null
#  name          :string           not null
#  provider_type :string           not null
#  slug          :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#
class Provider < ApplicationRecord
  has_many :games, dependent: :nullify

  encrypts :api_key

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: true
  validates :provider_type, presence: true
  validates :base_url, presence: true

  before_validation :generate_slug, on: :create

  scope :active, -> { where(active: true) }

  private

  def generate_slug
    self.slug ||= name&.parameterize
  end
end
