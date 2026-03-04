# frozen_string_literal: true

class TournamentRegistrationValidator < BaseValidator
  private

  def rules
    [
      Rules::Custom.new { |p, e|
        if p[:user].nil?
          e[:general] = "Authentication required"
        elsif p[:user].banned?
          e[:general] = "Your account is banned"
        end
      },

      Rules::Custom.new { |p, e|
        if p[:user].nil?
          e[:general] = "Authentication required"
        elsif p[:user].trust_score.to_f < Trust::ScoreCalculator::MATCH_CREATION_THRESHOLD
          e[:general] = "Your trust score is too low to join tournaments"
        end
      },

      Rules::Custom.new { |p, e|
        unless p[:tournament]&.registration?
          e[:general] = "Tournament is not accepting registrations"
        end
      },

      Rules::Custom.new { |p, e|
        if p[:tournament]&.full?
          e[:general] = "Tournament is full"
        end
      },

      Rules::Custom.new { |p, e|
        if p[:tournament] && p[:user] && p[:tournament].tournament_participants.exists?(user: p[:user])
          e[:general] = "You are already registered for this tournament"
        end
      },

      Rules::Presence.new(:in_game_name, message: "Please enter your in-game name"),
      Rules::Length.new(:in_game_name, min: 2, max: 50)
    ]
  end
end
