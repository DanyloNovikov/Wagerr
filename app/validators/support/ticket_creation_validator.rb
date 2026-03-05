# frozen_string_literal: true

class Support::TicketCreationValidator < BaseValidator
  private

  def rules
    [
      # Guard: raise immediately when user is nil so no subsequent rule runs against nil.
      Rules::Custom.new { |p, e|
        unless p[:user]
          e[:base] = "Authentication required"
          raise BaseValidator::ValidationError, e
        end
      },

      Rules::Custom.new { |p, e|
        if Support::Ticket.active.exists?(user: p[:user])
          e[:base] = "You already have an open support ticket"
        end
      },

      Rules::Presence.new(:subject, message: "Subject is required"),
      Rules::Length.new(:subject, min: 5, max: 255,
                        message: "Subject must be between 5 and 255 characters"),

      Rules::Presence.new(:initial_body, message: "Message body is required"),
      Rules::Length.new(:initial_body, min: 1, max: 4000,
                        message: "Message must be between 1 and 4000 characters"),

      Rules::Custom.new { |p, e|
        next unless p[:match_id].present?

        belongs_to_user = p[:user] && Match
          .joins(:match_players)
          .where(id: p[:match_id], match_players: { user_id: p[:user].id })
          .exists?

        e[:match_id] = "Match not found or does not belong to you" unless belongs_to_user
      }
    ]
  end
end
