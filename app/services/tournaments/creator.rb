# frozen_string_literal: true

class Tournaments::Creator
  def initialize(user:, game:, title:, max_participants:, entry_fee_wei:, prize_pool_model: "per_match", token: nil, currency: nil, private_tournament: false)
    @user = user
    @game = game
    @title = title
    @max_participants = max_participants.to_i
    @entry_fee_wei = entry_fee_wei
    @prize_pool_model = prize_pool_model
    @token = token || Token.available.find_by(code: currency || "STRK")
    @private_tournament = private_tournament
  end

  def call
    TournamentCreationValidator.new.validate!(
      user: @user, game: @game, token: @token, title: @title,
      max_participants: @max_participants, entry_fee_wei: @entry_fee_wei,
      prize_pool_model: @prize_pool_model
    )

    ActiveRecord::Base.transaction do
      attrs = {
        title: @title,
        game: @game,
        token: @token,
        creator: @user,
        max_participants: @max_participants,
        entry_fee_wei: @entry_fee_wei,
        prize_pool_model: @prize_pool_model,
        total_rounds: Math.log2(@max_participants).to_i,
        commission_rate: 3.5,
        private: @private_tournament
      }
      attrs[:invite_code] = Tournament.generate_unique_invite_code if @private_tournament

      tournament = Tournament.create!(attrs)
      tournament.open_registration!
      tournament
    end.tap do |tournament|
      tournament.broadcast_lobby_prepend
    end
  end
end
