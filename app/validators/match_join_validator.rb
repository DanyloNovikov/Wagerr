# frozen_string_literal: true

class MatchJoinValidator < BaseValidator
  private

  def rules
    [
      Rules::Custom.new { |p, e|
        unless p[:user]
          e[:general] = "Authentication required"
          raise BaseValidator::ValidationError, e
        end
      },

      Rules::Custom.new { |p, e|
        e[:general] = "Your account is banned" if p[:user].banned?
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
      Rules::Length.new(:in_game_name, min: 2, max: 50),

      Rules::Custom.new { |p, e|
        restrictions = p[:match]&.opponent_restrictions
        next if restrictions.blank?

        profile = p[:profile_data] || {}

        if restrictions["min_rating"] || restrictions["max_rating"]
          ratings = profile["ratings"] || {}
          best_rating = ratings.values.compact.max || 0

          if restrictions["min_rating"] && best_rating < restrictions["min_rating"]
            e[:general] = "Your rating (#{best_rating}) is below the minimum required (#{restrictions["min_rating"]})"
          end
          if restrictions["max_rating"] && best_rating > restrictions["max_rating"]
            e[:general] = "Your rating (#{best_rating}) exceeds the maximum allowed (#{restrictions["max_rating"]})"
          end
        end

        if restrictions["min_trophies"] || restrictions["max_trophies"]
          trophies = profile["trophies"].to_i

          if restrictions["min_trophies"] && trophies < restrictions["min_trophies"]
            e[:general] = "Your trophies (#{trophies}) are below the minimum required (#{restrictions["min_trophies"]})"
          end
          if restrictions["max_trophies"] && trophies > restrictions["max_trophies"]
            e[:general] = "Your trophies (#{trophies}) exceed the maximum allowed (#{restrictions["max_trophies"]})"
          end
        end
      }
    ]
  end
end
