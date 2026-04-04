# frozen_string_literal: true

class MatchCreationValidator < BaseValidator
  private

  def rules
    [
      Rules::Custom.new { |_p, e|
        e[:general] = "Match creation is temporarily disabled" if FeatureFlag.disabled?(FeatureFlag::MATCH)
      },

      Rules::Custom.new { |p, e|
        unless p[:user]
          e[:general] = "Authentication required"
          raise BaseValidator::ValidationError, e
        end
      },

      Rules::Custom.new { |p, e|
        e[:general] = "Your account is restricted from creating matches" unless p[:user].can_create_match?
      },

      Rules::Presence.new(:game_slug, message: "Please select a game"),

      Rules::Custom.new(:currency) { |p, e|
        if p[:token].blank?
          e[:currency] = "Please select a valid currency"
        elsif !p[:token].active?
          e[:currency] = "This currency is not available"
        end
      },

      Rules::Presence.new(:wager_amount, message: "Please enter a wager amount"),
      Rules::Numericality.new(:wager_amount, greater_than: 0, message: "Wager must be greater than zero"),

      Rules::Presence.new(:in_game_name, message: "Please enter your in-game name"),
      Rules::Length.new(:in_game_name, min: 2, max: 50)
    ]
  end
end
