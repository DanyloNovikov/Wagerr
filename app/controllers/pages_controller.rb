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
    @home_stats = {
      matches_played: Match.count,
      active_games: Game.active.count,
      players: User.count,
      total_wagered: Match.where(status: "settled").count
    }
    @game_match_counts = Match.where(status: %w[waiting matched])
      .group(:game_id).count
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
