# frozen_string_literal: true

require "rails_helper"

RSpec.describe LobbyBroadcastable, type: :model, broadcasts: true do
  # Match is the primary includer of this concern.
  let(:game) { create(:game) }
  let(:token) { create(:token) }

  describe "#broadcast_lobby_prepend" do
    context "when the match is public" do
      let(:match) { create(:match, game: game, token: token, private: false) }

      it "broadcasts a prepend to the global lobby stream" do
        expect(match).to receive(:broadcast_prepend_to).with(
          "lobby",
          hash_including(target: "lobby_matches")
        )
        expect(match).to receive(:broadcast_prepend_to).with(
          "lobby_game_#{game.slug}",
          hash_including(target: "lobby_matches")
        )

        match.broadcast_lobby_prepend
      end

      it "broadcasts a prepend to the game-scoped lobby stream" do
        broadcasts = []
        allow(match).to receive(:broadcast_prepend_to) { |stream, **| broadcasts << stream }

        match.broadcast_lobby_prepend

        expect(broadcasts).to include("lobby_game_#{game.slug}")
      end
    end

    context "when the match is private" do
      let(:match) { create(:match, game: game, token: token, private: true, invite_code: "ABCD1234") }

      it "does not broadcast to any lobby stream" do
        expect(match).not_to receive(:broadcast_prepend_to)

        match.broadcast_lobby_prepend
      end

      it "returns early without raising" do
        expect { match.broadcast_lobby_prepend }.not_to raise_error
      end
    end
  end

  describe "#broadcast_lobby_remove" do
    let(:match) { create(:match, game: game, token: token) }

    it "broadcasts a remove to the global lobby stream" do
      expect(match).to receive(:broadcast_remove_to).with("lobby", hash_including(:target))
      expect(match).to receive(:broadcast_remove_to).with("lobby_game_#{game.slug}", hash_including(:target))

      match.broadcast_lobby_remove
    end

    it "broadcasts a remove to the game-scoped lobby stream" do
      removed_from = []
      allow(match).to receive(:broadcast_remove_to) { |stream, **| removed_from << stream }

      match.broadcast_lobby_remove

      expect(removed_from).to include("lobby_game_#{game.slug}")
    end
  end
end
