# frozen_string_literal: true

class AutoVerifyMatchJob < ApplicationJob
  queue_as :default
  retry_on Faraday::TooManyRequestsError, wait: 5.seconds, attempts: 5
  retry_on Faraday::Error, wait: :polynomially_longer, attempts: 3

  MAX_NOT_FOUND_ATTEMPTS = 10
  MAX_ERROR_ATTEMPTS = 5

  def perform(match_id, attempt: 1)
    match = Match.find(match_id)
    return unless match.matched? || match.pending_verification?

    match.with_lock do
      match.reload
      match.submit_result! if match.matched?
    end

    verifier = build_verifier(match)
    result = verifier.verify

    case result[:status]
    when GameApi::BaseVerifier::STATUS_WINNER_FOUND
      handle_winner(match, result)
    when GameApi::BaseVerifier::STATUS_DRAW
      handle_draw(match, result)
    when GameApi::BaseVerifier::STATUS_NOT_FOUND
      handle_not_found(match, result, attempt)
    when GameApi::BaseVerifier::STATUS_ERROR
      handle_error(match, result, attempt)
    else
      Rails.logger.error("[AutoVerify] Match ##{match.id} received unknown verifier status: #{result[:status].inspect}")
    end

    match.broadcast_match_content
  end

  private

  def build_verifier(match)
    provider_type = match.game.provider&.provider_type
    case provider_type
    when "chess_com"
      GameApi::ChessComVerifier.new(match)
    when "supercell"
      GameApi::SupercellVerifier.new(match)
    else
      raise "Unknown provider_type: #{provider_type}"
    end
  end

  def handle_winner(match, result)
    winner_name = result[:winner_name]
    mp = match.match_players.find { |p| p.in_game_name&.downcase == winner_name&.downcase }

    unless mp
      Rails.logger.warn("[AutoVerify] Winner '#{winner_name}' not found in match ##{match.id} players")
      create_verification(match, "rejected", result, "Winner name from API does not match any player")
      match.update!(dispute_reason: "API winner name mismatch")
      match.dispute!
      return
    end

    ActiveRecord::Base.transaction do
      verification = create_verification(match, "confirmed", result, winner_user_id: mp.user.id)
      mp.update!(result: "win")
      match.match_players.where.not(id: mp.id).update_all(result: "loss")
      verification.update!(winner_user_id: mp.user.id)
      match.update!(winner: mp.user)
      match.verify!
    end

    # Stats & trust — outside transaction (non-critical counters)
    mp.user.increment!(:matches_won)
    match.players.where.not(id: mp.user.id).each { |loser| loser.increment!(:matches_lost) }
    Trust::ScoreCalculator.new(user: mp.user, event: :clean_match).call

    OracleSettlementJob.perform_later(match.id)

    Rails.logger.info("[AutoVerify] Match ##{match.id} winner: #{winner_name} (via #{result[:source]})")
  end

  def handle_draw(match, result)
    create_verification(match, "draw", result, "Game ended in a draw — commission settlement")
    match.update!(dispute_reason: "Game ended in a draw")
    match.dispute!
    OracleDrawSettlementJob.perform_later(match.id)

    Rails.logger.info("[AutoVerify] Match ##{match.id} ended in draw — settling with commission (via #{result[:source]})")
  end

  def handle_not_found(match, result, attempt)
    if attempt < MAX_NOT_FOUND_ATTEMPTS
      AutoVerifyMatchJob.set(wait: 3.minutes).perform_later(match.id, attempt: attempt + 1)
      Rails.logger.info("[AutoVerify] Match ##{match.id} game not found yet, retry #{attempt}/#{MAX_NOT_FOUND_ATTEMPTS}")
    else
      create_verification(match, "rejected", result, "Game not found after #{MAX_NOT_FOUND_ATTEMPTS} attempts")
      match.update!(dispute_reason: "Could not find game result via API after 30 minutes")
      match.dispute!
      notify_admin_disputed(match, "game_not_found")
      match.broadcast_match_content
      Rails.logger.warn("[AutoVerify] Match ##{match.id} gave up after #{MAX_NOT_FOUND_ATTEMPTS} attempts — awaiting admin resolution")
    end
  end

  def handle_error(match, result, attempt)
    error_msg = result.dig(:details, :message) || "Unknown API error"
    Rails.logger.error("[AutoVerify] Match ##{match.id} API error: #{error_msg}")

    if attempt < MAX_ERROR_ATTEMPTS
      AutoVerifyMatchJob.set(wait: 1.minute).perform_later(match.id, attempt: attempt + 1)
    else
      create_verification(match, "error", result, error_msg)
      match.update!(dispute_reason: "API verification failed: #{error_msg.truncate(200)}")
      match.dispute!
      notify_admin_disputed(match, "api_error")
      match.broadcast_match_content
    end
  end

  def notify_admin_disputed(match, reason)
    ActionCable.server.broadcast("support_admin", {
      type: "disputed_match",
      match_id: match.id,
      game: match.game.name,
      wager: match.wager_display,
      reason: reason,
      players: match.match_players.includes(:user).map { |mp| mp.user.display_name }
    })
  end

  def create_verification(match, status, result, error_message = nil, winner_user_id: nil)
    Verification.create!(
      match: match,
      status: status,
      winner_detected: result[:winner_name],
      confidence_score: result[:status] == GameApi::BaseVerifier::STATUS_WINNER_FOUND ? 100.0 : 0.0,
      raw_ai_response: result[:raw_response],
      source: result[:source] || "game_api",
      error_message: error_message,
      winner_user_id: winner_user_id,
      verified_at: Time.current
    )
  end
end
