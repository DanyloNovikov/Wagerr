# frozen_string_literal: true

class TournamentSerializer < BaseSerializer
  def initialize(record, viewer: nil)
    super(record)
    @viewer = viewer
  end

  def as_json
    {
      id: @record.id,
      slug: @record.slug,
      title: @record.title,
      status: @record.status,
      prize_pool_model: @record.prize_pool_model,
      max_participants: @record.max_participants,
      participants_count: @record.participants_count,
      entry_fee_display: @record.entry_fee_display,
      entry_fee_wei: @record.entry_fee_wei,
      commission_rate: @record.commission_rate,
      current_round: @record.current_round,
      total_rounds: @record.total_rounds,
      private: @record.private?,
      invite_code: viewer_is_participant? ? @record.invite_code : nil,
      game: { name: @record.game.name, slug: @record.game.slug },
      token: @record.token ? TokenSerializer.new(@record.token).as_json : nil,
      creator: { id: @record.creator.id, display_name: @record.creator.display_name },
      winner: @record.winner ? { id: @record.winner.id, display_name: @record.winner.display_name } : nil,
      started_at: @record.started_at,
      completed_at: @record.completed_at,
      created_at: @record.created_at
    }
  end

  def as_json_with_bracket
    as_json.merge(
      participants: TournamentParticipantSerializer.many(@record.tournament_participants.order(:seed)),
      bracket: @record.tournament_matches.order(:round_number, :slot_number).map do |tm|
        TournamentMatchSerializer.new(tm).as_json
      end
    )
  end

  private

  def viewer_is_participant?
    return false unless @viewer && @record.invite_code.present?

    @record.tournament_participants.any? { |tp| tp.user_id == @viewer.id } || @record.creator_id == @viewer.id
  end
end
