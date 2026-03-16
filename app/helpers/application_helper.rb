# frozen_string_literal: true

module ApplicationHelper
  def match_enabled?
    return @match_enabled_memo if defined?(@match_enabled_memo)

    @match_enabled_memo = FeatureFlag.enabled?(FeatureFlag::MATCH)
  end

  def tournament_enabled?
    return @tournament_enabled_memo if defined?(@tournament_enabled_memo)

    @tournament_enabled_memo = FeatureFlag.enabled?(FeatureFlag::TOURNAMENT)
  end
end
