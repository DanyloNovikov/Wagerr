# frozen_string_literal: true

module TournamentBroadcastable
  extend ActiveSupport::Concern
  include ActionView::RecordIdentifier

  def broadcast_lobby_prepend
    return if self.private?

    broadcast_prepend_to("tournaments_lobby",
      target: "tournament_list",
      partial: "tournaments/tournament_card",
      locals: { tournament: self })
  rescue StandardError => e
    Rails.logger.warn("[TournamentBroadcast] prepend failed: #{e.message}")
  end

  def broadcast_lobby_remove
    broadcast_remove_to("tournaments_lobby", target: dom_id(self))
  rescue StandardError => e
    Rails.logger.warn("[TournamentBroadcast] remove failed: #{e.message}")
  end

  def broadcast_bracket_update
    loaded = Tournament.includes(
      tournament_participants: :user,
      tournament_matches: [
        { player1_participant: :user },
        { player2_participant: :user },
        { winner_participant: :user }
      ]
    ).find(id)

    broadcast_replace_to("tournament_#{id}",
      target: "bracket_content",
      partial: "tournaments/bracket",
      locals: { tournament: loaded })
  rescue StandardError => e
    Rails.logger.warn("[TournamentBroadcast] bracket update failed: #{e.message}")
  end

end
