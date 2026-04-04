# frozen_string_literal: true

class UsersController < ApplicationController
  include JwtAuthenticatable
  skip_forgery_protection only: :update_me
  before_action :authenticate_user_from_token!

  def me
    render json: { user: UserSerializer.new(current_jwt_user).full }
  end

  def update_me
    current_jwt_user.update!(user_params)
    upsert_game_defaults if params[:game_defaults].present?
    render json: { user: UserSerializer.new(current_jwt_user).full }
  end

  def game_stats
    stats = current_jwt_user.match_players
      .joins(match: :game)
      .where.not(result: nil)
      .group("games.name", "games.slug")
      .select(
        "games.name AS game_name",
        "games.slug AS game_slug",
        "COUNT(*) AS total",
        "COUNT(*) FILTER (WHERE match_players.result = 'win') AS wins",
        "COUNT(*) FILTER (WHERE match_players.result = 'loss') AS losses",
        "COUNT(*) FILTER (WHERE match_players.result = 'draw') AS draws"
      )

    render json: { game_stats: GameStatSerializer.many(stats) }
  end

  private

  def user_params
    params.permit(:nickname)
  end

  def upsert_game_defaults
    active_slugs = Game.active.pluck(:slug)
    params[:game_defaults].to_unsafe_h.slice(*active_slugs).each do |slug, name|
      game = Game.find_by(slug: slug)
      next unless game

      name = name.to_s.strip
      setting = current_jwt_user.user_game_settings.find_or_initialize_by(game: game)

      if name.blank?
        setting.destroy if setting.persisted?
      else
        setting.update!(default_in_game_name: name)
      end
    end
  end
end
