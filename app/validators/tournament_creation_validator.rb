# frozen_string_literal: true

class TournamentCreationValidator < BaseValidator
  ALLOWED_SIZES = [ 4, 8, 16, 32 ].freeze
  ALLOWED_MODELS = %w[per_match pooled].freeze

  private

  def rules
    [
      Rules::Custom.new { |_p, e|
        e[:general] = "Tournament creation is temporarily disabled" if FeatureFlag.disabled?(FeatureFlag::TOURNAMENT)
      },

      Rules::Custom.new { |p, e|
        if p[:user].nil?
          e[:general] = "Authentication required"
        elsif !p[:user].can_create_match?
          e[:general] = "Your account is restricted from creating tournaments"
        end
      },

      Rules::Presence.new(:title, message: "Please enter a tournament title"),
      Rules::Length.new(:title, min: 2, max: 60),

      Rules::Custom.new { |p, e|
        e[:game] = "Please select a game" unless p[:game]&.active?
      },

      Rules::Custom.new { |p, e|
        if p[:token].blank?
          e[:currency] = "Please select a valid currency"
        elsif !p[:token].active?
          e[:currency] = "This currency is not available"
        end
      },

      Rules::Custom.new { |p, e|
        unless ALLOWED_SIZES.include?(p[:max_participants].to_i)
          e[:max_participants] = "Must be 4, 8, 16, or 32"
        end
      },

      Rules::Presence.new(:entry_fee_wei, message: "Please enter an entry fee"),
      Rules::Numericality.new(:entry_fee_wei, greater_than: 0, message: "Entry fee must be greater than zero"),

      Rules::Custom.new { |p, e|
        unless ALLOWED_MODELS.include?(p[:prize_pool_model])
          e[:prize_pool_model] = "Must be per_match or pooled"
        end
      }
    ]
  end
end
