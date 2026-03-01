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
    Match.where(status: "waiting").where("created_at < ?", 2.hours.ago).find_each do |match|
      match.cancel!
      match.broadcast_lobby_remove
      refund_if_deposited(match)
    rescue AASM::InvalidTransition => e
      Rails.logger.warn("Could not cancel stale match #{match.id}: #{e.message}")
    end
  end

  # Cancel matches where deposits stalled for over 30 minutes
  def cancel_stalled_deposit_matches
    Match.where(status: "pending_deposits").where("updated_at < ?", 30.minutes.ago).find_each do |match|
      match.cancel!
      match.broadcast_lobby_remove
      refund_if_deposited(match)
    rescue AASM::InvalidTransition => e
      Rails.logger.warn("Could not cancel stalled match #{match.id}: #{e.message}")
    end
  end

  def refund_if_deposited(match)
    return unless match.match_players.where(deposited: true).exists?

    OracleRefundJob.perform_later(match.id)
  end
end
