# frozen_string_literal: true

module LobbyBroadcastable
  extend ActiveSupport::Concern

  def broadcast_lobby_prepend
    return if self.private?

    broadcast_prepend_to("lobby", target: "lobby_matches", partial: "matches/match_card", locals: { match: self })
    broadcast_prepend_to("lobby_game_#{game.slug}", target: "lobby_matches", partial: "matches/match_card", locals: { match: self })
  rescue StandardError => e
    Rails.logger.warn("[LobbyBroadcast] prepend failed: #{e.message}")
  end

  def broadcast_lobby_remove
    broadcast_remove_to("lobby", target: dom_id(self))
    broadcast_remove_to("lobby_game_#{game.slug}", target: dom_id(self))
  rescue StandardError => e
    Rails.logger.warn("[LobbyBroadcast] remove failed: #{e.message}")
  end

  private

  def dom_id(record)
    ActionView::RecordIdentifier.dom_id(record)
  end
end
