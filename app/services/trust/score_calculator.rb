# frozen_string_literal: true

class Trust::ScoreCalculator
  ADJUSTMENTS = {
    clean_match: 1.0,
    fraud_detected: -15.0,
    dispute_lost: -10.0,
    dispute_won: 2.0,
    api_mismatch: -20.0
  }.freeze

  AUTO_BAN_THRESHOLD = 10.0
  MATCH_CREATION_THRESHOLD = 30.0

  def initialize(user:, event:)
    @user = user
    @event = event
  end

  def call
    adjustment = ADJUSTMENTS[@event] || 0.0

    @user.with_lock do
      new_score = (@user.trust_score + adjustment).clamp(0.0, 100.0)
      @user.update!(trust_score: new_score)

      if new_score < AUTO_BAN_THRESHOLD && !@user.banned?
        @user.update!(banned: true, ban_reason: "Trust score dropped below #{AUTO_BAN_THRESHOLD}")
      end

      new_score
    end
  end
end
