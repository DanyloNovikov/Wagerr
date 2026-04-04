# frozen_string_literal: true

class TournamentsController < ApplicationController
  include JwtAuthenticatable

  JSON_ACTIONS = [ :create, :validate, :register, :cancel ].freeze
  AUTH_ACTIONS = [ :create, :validate, :register, :cancel ].freeze

  skip_forgery_protection only: JSON_ACTIONS
  before_action :authenticate_user_from_token!, only: AUTH_ACTIONS
  before_action :set_tournament, only: [ :register, :cancel ]
  before_action :check_feature_flag, only: [ :index, :new, :create, :validate ]

  def new
    @games = Game.active.order(:position, :name)
    @tokens = Token.available
    render "pages/create_tournament"
  end

  def index
    @games = Game.active.order(:position, :name)
    @selected_game = params[:game].present? ? Game.find_by(slug: params[:game]) : nil

    scope = Tournament.open_lobby.includes(:game, :token, :creator)
    scope = scope.where(game: @selected_game) if @selected_game
    scope = scope.where("tournaments.id < ?", params[:cursor].to_i) if params[:cursor].present?

    records = scope.limit(21).to_a
    @has_next_page = records.size > 20
    @tournaments = records.first(20)
    @next_cursor = @tournaments.last&.id

    respond_to do |format|
      format.html
      format.json { render json: { tournaments: @tournaments.map { |t| TournamentSerializer.new(t).as_json } } }
    end
  end

  def show
    scope = Tournament.includes(
      :game, :token, :creator, :winner,
      tournament_participants: :user,
      tournament_matches: [ { player1_participant: :user }, { player2_participant: :user }, { winner_participant: :user }, :match ]
    )
    @tournament = scope.find_by!(slug: params[:id])

    if @tournament.private?
      viewer = current_jwt_user_if_present
      raise ActiveRecord::RecordNotFound unless viewer && @tournament.tournament_participants.exists?(user: viewer)
    end
  end

  def show_by_invite
    code = params[:code].to_s

    unless code.match?(InviteCodeGenerator::CODE_FORMAT)
      raise ActiveRecord::RecordNotFound
    end

    @tournament = Tournament.includes(
      :game, :token, :creator, :winner,
      tournament_participants: :user,
      tournament_matches: [ { player1_participant: :user }, { player2_participant: :user }, { winner_participant: :user }, :match ]
    ).find_by!(invite_code: code, private: true)

    render :show
  end

  def validate
    game = Game.active.find_by(slug: params[:game_slug])
    token_record = Token.available.find_by(code: params[:currency] || "STRK")

    TournamentCreationValidator.new.validate!(
      user: current_jwt_user, game: game, token: token_record,
      title: params[:title], max_participants: params[:max_participants],
      entry_fee_wei: params[:entry_fee_wei], prize_pool_model: params[:prize_pool_model] || "per_match"
    )

    render json: {
      valid: true,
      token: token_record ? TokenSerializer.new(token_record).compact : nil
    }
  end

  def create
    game = Game.active.find_by(slug: params[:game_slug])

    tournament = Tournaments::Creator.new(
      user: current_jwt_user,
      game: game,
      title: params[:title],
      max_participants: params[:max_participants],
      entry_fee_wei: params[:entry_fee_wei],
      prize_pool_model: params[:prize_pool_model] || "per_match",
      currency: params[:currency],
      private_tournament: ActiveModel::Type::Boolean.new.cast(params[:private]) || false
    ).call

    render json: { tournament: TournamentSerializer.new(tournament, viewer: current_jwt_user).as_json }, status: :created
  end

  def register
    participant = Tournaments::Registrar.new(
      user: current_jwt_user,
      tournament: @tournament,
      in_game_name: params[:in_game_name]
    ).call

    render json: { participant: TournamentParticipantSerializer.new(participant).as_json }
  end

  def cancel
    Tournaments::Canceller.new(tournament: @tournament, user: current_jwt_user).call
    render json: { status: "cancelled" }
  end

  private

  def set_tournament
    scope = Tournament.includes(:game, :token, :creator, :winner, tournament_participants: :user)
    @tournament = scope.find_by!(slug: params[:id])
  end

  def check_feature_flag
    unless FeatureFlag.enabled?(FeatureFlag::TOURNAMENT)
      @disabled_feature = "Tournament creation"
      return render "pages/feature_disabled", status: :service_unavailable
    end
  end
end
