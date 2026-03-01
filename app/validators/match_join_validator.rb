# frozen_string_literal: true

class MatchJoinValidator < BaseValidator
  private

  def rules
    [
      Rules::Custom.new { |p, e|
        e[:general] = "Your account is banned" if p[:user]&.banned?
      },

      Rules::Custom.new { |p, e|
        e[:general] = "Cannot join your own match" if p[:match]&.creator == p[:user]
      },

      Rules::Custom.new { |p, e|
        e[:general] = "Match is full" if p[:match]&.full?
      },

      Rules::Custom.new { |p, e|
        creator_mp = p[:match]&.match_players&.find_by(role: "creator")
        e[:general] = "Creator has not deposited yet" unless creator_mp&.deposited?
      },

      Rules::Presence.new(:in_game_name, message: "Please enter your in-game name"),
      Rules::Length.new(:in_game_name, min: 2, max: 50)
    ]
  end
end
