# frozen_string_literal: true

class PagesController < ApplicationController
  def home
    @games = Game.active.order(:position, :name)
    @recent_matches = Match.where(status: %w[waiting matched])
      .includes(:game, match_players: :user)
      .order(created_at: :desc)
      .limit(6)
    @recent_tournaments = Tournament.open_lobby
      .includes(:game, :creator, :token)
      .limit(3)
    @home_stats = Rails.cache.fetch("home_stats", expires_in: 10.minutes) do
      {
        matches_played: Match.count,
        active_games: Game.active.count,
        players: User.count,
        total_wagered: Match.where(status: "settled").count
      }
    end
    @game_match_counts = Rails.cache.fetch("game_match_counts", expires_in: 5.minutes) do
      Match.where(status: %w[waiting matched]).group(:game_id).count
    end
  end

  def profile
    @games = Game.active.order(:position, :name)
  end

  def my_matches
  end

  def create_match
    @games = Game.active.order(:position, :name)
    @tokens = Token.available
  end

  def create_tournament
    @games = Game.active.order(:position, :name)
    @tokens = Token.available
  end

  def support
  end
end
