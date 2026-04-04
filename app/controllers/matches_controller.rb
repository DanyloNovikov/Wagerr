# frozen_string_literal: true

class MatchesController < ApplicationController
  include JwtAuthenticatable

  JSON_ACTIONS = [ :create, :join, :cancel, :confirm_deposit, :validate, :validate_join, :surrender ].freeze
  AUTH_ACTIONS = [ :create, :join, :cancel, :confirm_deposit, :validate, :validate_join, :my_matches, :surrender ].freeze

  skip_forgery_protection only: JSON_ACTIONS
  before_action :authenticate_user_from_token!, only: AUTH_ACTIONS
  before_action :set_match, only: [ :show, :validate_join, :join, :cancel, :confirm_deposit, :surrender ]
  before_action :check_feature_flag, only: [ :index, :new, :create, :validate, :validate_join ]

  def new
    @games = Game.active.order(:position, :name)
    @tokens = Token.available
    render "pages/create_match"
  end

  def index
    @games = Game.active.order(:position, :name)
    @selected_game = params[:game].present? ? Game.find_by(slug: params[:game]) : nil

    scope = Match.open_lobby.includes(:game, :token, match_players: :user)
    scope = scope.where(game: @selected_game) if @selected_game
    if params[:cursor].present?
      begin
        cursor_time = Time.zone.parse(params[:cursor])
        scope = scope.where("matches.created_at < ?", cursor_time)
      rescue ArgumentError
        # Ignore malformed cursor — return first page
      end
    end

    records = scope.limit(21).to_a
    @has_next_page = records.size > 20
    @matches = records.first(20)
    @next_cursor = @matches.last&.created_at&.iso8601(6)

    respond_to do |format|
      format.html
      format.turbo_stream
    end
  end

  def show
    if @match.private?
      viewer = current_jwt_user_if_present

      raise ActiveRecord::RecordNotFound unless viewer && @match.match_players.exists?(user: viewer)
    end
  end

  def show_by_invite
    code = params[:code].to_s

    raise ActiveRecord::RecordNotFound unless code.match?(InviteCodeGenerator::CODE_FORMAT)

    @match = Match.includes(
      :game,
      :token,
      :winner,
      :verifications,
      match_players: :user
    ).find_by!(invite_code: code, private: true)

    render :show
  end

  def validate
    game = Game.active.find_by(slug: params[:game_slug])
    token_record = Token.available.find_by(code: params[:currency] || "STRK")

    MatchCreationValidator.new.validate!(
      user: current_jwt_user,
      game_slug: game,
      token: token_record,
      wager_amount: params[:wager_amount_wei],
      in_game_name: params[:in_game_name]
    )

    verify_player_exists!(game, params[:in_game_name])

    reserved_id = Match.reserve_id
    profile = fetch_player_profile(game, params[:in_game_name])

    render json: {
      reserved_match_id: reserved_id,
      token: token_record ? TokenSerializer.new(token_record).compact : nil,
      player_profile: profile
    }
  end

  def create
    game = Game.active.find_by(slug: params[:game_slug])
    profile = fetch_player_profile(game, params[:in_game_name])

    match = Matches::Creator.new(
      user: current_jwt_user,
      game: game,
      wager_amount_wei: params[:wager_amount_wei],
      in_game_name: params[:in_game_name],
      currency: params[:currency],
      reserved_id: params[:reserved_match_id],
      deposit_tx_hash: params[:deposit_tx_hash],
      profile_data: profile,
      private_match: ActiveModel::Type::Boolean.new.cast(params[:private]) || false,
      opponent_restrictions: params[:opponent_restrictions]&.permit(:min_rating, :max_rating, :min_trophies, :max_trophies)&.to_h&.presence
    ).call

    render json: {
      match: MatchSerializer.new(match, viewer: current_jwt_user).as_json
    }, status: :created
  end

  def validate_join
    verify_player_exists!(@match.game, params[:in_game_name])
    profile = fetch_player_profile(@match.game, params[:in_game_name])

    MatchJoinValidator.new.validate!(
      user: current_jwt_user,
      match: @match,
      in_game_name: params[:in_game_name],
      profile_data: profile
    )

    render json: { valid: true, player_profile: profile }
  end

  def join
    verify_player_exists!(@match.game, params[:in_game_name])
    profile = fetch_player_profile(@match.game, params[:in_game_name])

    match = Matches::Joiner.new(
      user: current_jwt_user,
      match: @match,
      in_game_name: params[:in_game_name],
      profile_data: profile,
      deposit_tx_hash: params[:deposit_tx_hash],
      invite_code: params[:invite_code]
    ).call

    render json: {
      match: MatchSerializer.new(match, viewer: current_jwt_user).as_json
    }
  end

  def cancel
    match = Matches::Canceller.new(user: current_jwt_user, match: @match).call

    render json: {
      match: MatchSerializer.new(match, viewer: current_jwt_user).as_json
    }
  end

  TX_HASH_FORMAT = /\A0x[0-9a-fA-F]{1,64}\z/

  def confirm_deposit
    unless params[:tx_hash]&.match?(TX_HASH_FORMAT)
      return render json: { error: "Invalid transaction hash format" }, status: :unprocessable_entity
    end

    mp = @match.match_players.find_by!(user: current_jwt_user)
    return render json: { status: "already_confirmed" } if mp.deposited?

    mp.update!(deposit_tx_hash: params[:tx_hash])
    ConfirmDepositJob.perform_later(@match.id, current_jwt_user.id, params[:tx_hash])

    render json: { status: "confirming", tx_hash: params[:tx_hash] }
  end

  def surrender
    mp = @match.match_players.find_by(user: current_jwt_user)
    return render json: { error: "Not a player in this match" }, status: :forbidden unless mp

    ActiveRecord::Base.transaction do
      @match.with_lock do
        @match.reload
        return render json: { error: "Cannot surrender in this state" }, status: :unprocessable_entity unless @match.matched? || @match.pending_verification?

        winner_mp = @match.match_players.where.not(id: mp.id).first
        return render json: { error: "Opponent not found" }, status: :unprocessable_entity unless winner_mp

        Verification.create!(
          match: @match, status: "confirmed", source: "surrender",
          winner_detected: winner_mp.in_game_name,
          winner_user_id: winner_mp.user_id,
          confidence_score: 100.0,
          verified_at: Time.current
        )

        mp.update!(result: "loss")
        winner_mp.update!(result: "win")
        @match.update!(winner: winner_mp.user)
        @match.forfeit!
      end
    end

    # Stats outside transaction (non-critical)
    winner_mp = @match.match_players.find_by(result: "win")
    winner_mp.user.increment!(:matches_won)
    current_jwt_user.increment!(:matches_lost)
    Trust::ScoreCalculator.new(user: winner_mp.user, event: :clean_match).call

    OracleSettlementJob.perform_later(@match.id)
    @match.broadcast_match_content

    render json: { status: "surrendered", winner: winner_mp.user.display_name }
  end

  def my_matches
    matches = current_jwt_user.matches
      .includes(:game, :token, match_players: :user)
      .order(created_at: :desc)
      .limit([ (params[:per_page].to_i.nonzero? || 20), 100 ].min)
      .offset([ params[:offset].to_i, 0 ].max)

    render json: { matches: matches.map { |m| MatchSerializer.new(m, viewer: current_jwt_user).as_json } }
  end

  private

  def set_match
    scope = Match.includes(:game, :token, :winner, :verifications, match_players: :user)
    @match = scope.find_by!(slug: params[:id])
  end

  def verify_player_exists!(game, in_game_name)
    return unless game&.provider

    lookup = GameApi::PlayerLookup.new(game)
    unless lookup.exists?(in_game_name)
      raise ::BaseValidator::ValidationError.new({ in_game_name: "Player not found in #{game.name}. Check your in-game name." })
    end
  end

  def fetch_player_profile(game, in_game_name)
    return nil unless game&.provider

    GameApi::PlayerLookup.new(game).fetch_profile(in_game_name)
  end

  def check_feature_flag
    unless FeatureFlag.enabled?(FeatureFlag::MATCH)
      @disabled_feature = "Match"
      render "pages/feature_disabled", status: :service_unavailable
    end
  end
end
