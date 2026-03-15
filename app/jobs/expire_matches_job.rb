# frozen_string_literal: true

class ExpireMatchesJob < ApplicationJob
  queue_as :default

  def perform
    cancel_stale_waiting_matches
    cancel_stalled_deposit_matches
  end

  private

  # Cancel matches waiting for a challenger for over 2 hours
  def cancel_stale_waiting_matches
    Match.where(status: "waiting").where("created_at < ?", 2.hours.ago).includes(:game, :match_players).find_each do |match|
      match.cancel!
      match.broadcast_lobby_remove
      match.enqueue_refund_if_deposited
    rescue AASM::InvalidTransition => e
      Rails.logger.warn("Could not cancel stale match #{match.id}: #{e.message}")
    end
  end

  # Cancel matches where deposits stalled for over 30 minutes
  def cancel_stalled_deposit_matches
    Match.where(status: "pending_deposits").where("updated_at < ?", 30.minutes.ago).includes(:game, :match_players).find_each do |match|
      match.cancel!
      match.broadcast_lobby_remove
      match.enqueue_refund_if_deposited
    rescue AASM::InvalidTransition => e
      Rails.logger.warn("Could not cancel stalled match #{match.id}: #{e.message}")
    end
  end
end
