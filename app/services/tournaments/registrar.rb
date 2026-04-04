# frozen_string_literal: true

class Tournaments::Registrar
  def initialize(user:, tournament:, in_game_name:)
    @user = user
    @tournament = tournament
    @in_game_name = in_game_name
  end

  def call
    participant = nil
    should_lock = false

    ActiveRecord::Base.transaction do
      tournament = Tournament.lock.find(@tournament.id)

      TournamentRegistrationValidator.new.validate!(
        user: @user, tournament: tournament, in_game_name: @in_game_name
      )

      participant = TournamentParticipant.create!(
        tournament: tournament,
        user: @user,
        in_game_name: @in_game_name
      )

      should_lock = tournament.tournament_participants.count >= tournament.max_participants
    end

    LockTournamentJob.perform_later(@tournament.id) if should_lock

    participant
  end
end
