# frozen_string_literal: true

require "rails_helper"

RSpec.describe Matches::Creator do
  let(:user) { create(:user) }
  let(:game) { create(:game) }
  let!(:token) { create(:token) }

  describe "#call" do
    it "creates a persisted waiting match with correct token" do
      match = described_class.new(
        user: user,
        game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK"
      ).call

      expect(match).to be_persisted
      expect(match).to be_waiting
      expect(match.token).to eq(token)
    end

    it "creates a creator player for the match" do
      match = described_class.new(
        user: user,
        game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK"
      ).call

      expect(match.match_players.count).to eq(1)
      expect(match.match_players.first.role).to eq("creator")
      expect(match.match_players.first.user).to eq(user)
    end

    it "accepts token object directly" do
      match = described_class.new(
        user: user,
        game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        token: token
      ).call

      expect(match.token).to eq(token)
    end

    it "raises if user is banned" do
      user.update!(banned: true)

      expect {
        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises if trust score is too low" do
      user.update!(trust_score: 5)

      expect {
        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises if token not found" do
      expect {
        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "NONEXISTENT"
        ).call
      }.to raise_error(BaseValidator::ValidationError)
    end

    context "when private_match is false" do
      it "creates a public match" do
        match = described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private_match: false
        ).call

        expect(match.private).to be(false)
      end

      it "does not generate an invite code" do
        match = described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private_match: false
        ).call

        expect(match.invite_code).to be_nil
      end
    end

    context "when private_match is true" do
      let(:private_match_call) do
        described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private_match: true
        ).call
      end

      it "creates a private match" do
        expect(private_match_call.private).to be(true)
      end

      it "generates an 8-character alphanumeric uppercase invite code" do
        expect(private_match_call.invite_code).to match(/\A[A-Z0-9]{8}\z/)
      end

      it "persists the invite code" do
        match = private_match_call

        expect(match.reload.invite_code).to be_present
      end

      it "creates the match in waiting state" do
        expect(private_match_call).to be_waiting
      end

      it "creates a creator match player" do
        match = private_match_call

        expect(match.match_players.first.role).to eq("creator")
        expect(match.match_players.first.user).to eq(user)
      end
    end

    context "when private_match defaults" do
      it "creates a public match when private_match param is omitted" do
        match = described_class.new(
          user: user,
          game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call

        expect(match.private).to be(false)
        expect(match.invite_code).to be_nil
      end
    end

    context "with reserved_id" do
      it "uses the pre-reserved ID" do
        reserved = Match.reserve_id
        match = described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          reserved_id: reserved
        ).call

        expect(match.id).to eq(reserved)
      end
    end

    context "with deposit_tx_hash" do
      before do
        allow(ConfirmDepositJob).to receive(:perform_later)
        allow_any_instance_of(Match).to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance
      end

      it "marks creator as deposited" do
        match = described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          deposit_tx_hash: "0xabc"
        ).call

        expect(match.match_players.first.deposited).to be true
        expect(match.match_players.first.deposit_tx_hash).to eq("0xabc")
      end

      it "enqueues ConfirmDepositJob" do
        match = described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          deposit_tx_hash: "0xabc"
        ).call

        expect(ConfirmDepositJob).to have_received(:perform_later).with(match.id, user.id, "0xabc")
      end

      it "broadcasts lobby_prepend" do
        expect_any_instance_of(Match).to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance

        described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          deposit_tx_hash: "0xabc"
        ).call
      end
    end

    context "without deposit_tx_hash" do
      it "does not enqueue ConfirmDepositJob" do
        expect {
          described_class.new(
            user: user, game: game,
            wager_amount_wei: "100000000000000000",
            in_game_name: "Player#123",
            currency: "STRK"
          ).call
        }.not_to have_enqueued_job(ConfirmDepositJob)
      end
    end

    it "stores profile_data on the match_player" do
      profile = { name: "TestPlayer", trophies: 5000 }
      match = described_class.new(
        user: user, game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK",
        profile_data: profile
      ).call

      expect(match.match_players.first.profile_data).to eq(profile.stringify_keys)
    end

    it "stores in_game_name on the match_player" do
      match = described_class.new(
        user: user, game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "MyIGN",
        currency: "STRK"
      ).call

      expect(match.match_players.first.in_game_name).to eq("MyIGN")
    end

    it "calls GameDefaultUpdater" do
      expect(GameDefaultUpdater).to receive(:call).with(user: user, game: game, in_game_name: "Player#123")

      described_class.new(
        user: user, game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK"
      ).call
    end

    it "generates a slug on the match" do
      match = described_class.new(
        user: user, game: game,
        wager_amount_wei: "100000000000000000",
        in_game_name: "Player#123",
        currency: "STRK"
      ).call

      expect(match.slug).to be_present
    end

    context "when opponent_restrictions is provided" do
      let(:restrictions) { { "min_rating" => 800, "max_rating" => 1500 } }

      it "persists opponent_restrictions on the match record" do
        match = described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          opponent_restrictions: restrictions
        ).call

        expect(match.reload.opponent_restrictions).to eq(restrictions)
      end
    end

    context "when opponent_restrictions is not provided" do
      it "leaves opponent_restrictions nil on the match record" do
        match = described_class.new(
          user: user, game: game,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        ).call

        expect(match.reload.opponent_restrictions).to be_nil
      end
    end
  end
end
