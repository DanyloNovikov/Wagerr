# frozen_string_literal: true

class GameStatSerializer
  def initialize(stat)
    @stat = stat
  end

  def as_json
    total = @stat.total.to_i
    wins = @stat.wins.to_i

    {
      game_name: @stat.game_name,
      game_slug: @stat.game_slug,
      wins: wins,
      losses: @stat.losses.to_i,
      draws: @stat.draws.to_i,
      total: total,
      win_rate: total > 0 ? (wins.to_f / total * 100).round(1) : 0
    }
  end

  def self.many(collection)
    collection.map { |stat| new(stat).as_json }
  end
end
