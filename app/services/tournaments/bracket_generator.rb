# frozen_string_literal: true

class Tournaments::BracketGenerator
  def initialize(tournament)
    @tournament = tournament
  end

  def call
    participants = @tournament.tournament_participants.to_a.shuffle

    raise ArgumentError, "Cannot generate bracket with 0 participants" if participants.empty?

    bracket_size = TournamentMath.next_power_of_2(participants.size)
    total_rounds = Math.log2(bracket_size).to_i

    # Pad with nil for byes
    slots = participants + Array.new(bracket_size - participants.size, nil)

    ActiveRecord::Base.transaction do
      # Assign seeds inside transaction for consistency
      participants.each_with_index do |p, i|
        p.update!(seed: i + 1)
      end

      # Batch-create all tournament match slots for all rounds in one INSERT
      # Build from final round backward so we can wire next_match_id afterward
      now = Time.current
      rows = []
      total_rounds.downto(1) do |round|
        slots_in_round = bracket_size / (2**round)
        slots_in_round.times do |slot_idx|
          rows << {
            tournament_id: @tournament.id,
            round_number: round,
            slot_number: slot_idx + 1,
            created_at: now,
            updated_at: now
          }
        end
      end
      TournamentMatch.insert_all!(rows)

      # Reload created records into the keyed lookup hash
      all_matches = {}
      TournamentMatch.where(tournament: @tournament).each do |tm|
        all_matches[[ tm.round_number, tm.slot_number ]] = tm
      end

      # Wire next_match_id: slot N in round R feeds into slot ceil(N/2) in round R+1
      1.upto(total_rounds - 1) do |round|
        slots_in_round = bracket_size / (2**round)
        slots_in_round.times do |slot_idx|
          slot_num = slot_idx + 1
          next_slot = ((slot_num - 1) / 2) + 1
          tm = all_matches[[ round, slot_num ]]
          next_tm = all_matches[[ round + 1, next_slot ]]
          tm.update!(next_match_id: next_tm.id) if next_tm
        end
      end

      # Populate round 1 with participants
      r1_match_count = bracket_size / 2
      r1_match_count.times do |i|
        tm = all_matches[[ 1, i + 1 ]]
        p1 = slots[i * 2]
        p2 = slots[i * 2 + 1]

        if p1 && p2
          tm.update!(player1_participant_id: p1.id, player2_participant_id: p2.id)
        elsif p1 && p2.nil?
          # Bye: p1 auto-advances
          tm.update!(player1_participant_id: p1.id, bye: true, winner_participant_id: p1.id)
        elsif p1.nil? && p2
          # Bye: p2 auto-advances
          tm.update!(player2_participant_id: p2.id, bye: true, winner_participant_id: p2.id)
        end
      end

      # Process bye advancements (fill next round slots)
      all_matches.values.select(&:bye?).each do |bye_match|
        next unless bye_match.next_match

        bye_match.next_match.fill_player_slot!(bye_match.winner_participant)
      end
    end

    @tournament
  end
end
