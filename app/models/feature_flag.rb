# frozen_string_literal: true

class FeatureFlag < ApplicationRecord
  validates :key, presence: true, uniqueness: true

  MATCH = "match"
  TOURNAMENT = "tournament"

  CACHE_TTL = 1.minute

  after_commit :bust_cache

  def self.enabled?(key)
    Rails.cache.fetch("feature_flag/#{key}", expires_in: CACHE_TTL) do
      flag = find_by(key: key)
      flag.nil? || flag.enabled?
    end
  rescue StandardError
    # Fallback to DB query if cache store is unavailable
    flag = find_by(key: key)
    flag.nil? || flag.enabled?
  end

  def self.disabled?(key)
    !enabled?(key)
  end

  private

  def bust_cache
    Rails.cache.delete("feature_flag/#{key}")
  end
end
