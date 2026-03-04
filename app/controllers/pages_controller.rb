# frozen_string_literal: true

class PagesController < ApplicationController
  def home
    @games = Game.active.order(:position, :name)
    @recent_matches = Match.where(status: %w[waiting matched])
      .includes(:game, match_players: :user)
      .order(created_at: :desc)
      .limit(6)
  end

  def profile
    @games = Game.active.order(:position, :name)
  end

  def my_matches
    @status_filter = params[:status]
    @games = Game.active.order(:position, :name)
  end

  def create_match
    @games = Game.active.order(:position, :name)
    @tokens = Token.available
  end

  def create_tournament
    @games = Game.active.order(:position, :name)
    @tokens = Token.available
  end
end
