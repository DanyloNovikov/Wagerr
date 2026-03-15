# frozen_string_literal: true

require "rails_helper"

RSpec.describe Tournaments::Creator do
  let(:user) { create(:user) }
  let(:game) { create(:game) }
  let!(:token) { create(:token) }

  def call_service(overrides = {})
    described_class.new(
      user: user,
      game: game,
      title: "Summer Championship",
      max_participants: 4,
      entry_fee_wei: "100000000000000000",
      prize_pool_model: "per_match",
      **overrides
    ).call
  end

  describe "#call" do
    it "creates a persisted tournament in registration status" do
      tournament = call_service
      expect(tournament).to be_persisted
      expect(tournament).to be_registration
    end

    it "sets the correct attributes on the created tournament" do
      tournament = call_service(title: "Grand Prix", max_participants: 8)
      expect(tournament.title).to eq("Grand Prix")
      expect(tournament.max_participants).to eq(8)
      expect(tournament.token).to eq(token)
      expect(tournament.creator).to eq(user)
      expect(tournament.game).to eq(game)
    end

    it "calculates total_rounds from max_participants" do
      # 4 participants → log2(4) = 2 rounds
      tournament = call_service(max_participants: 4)
      expect(tournament.total_rounds).to eq(2)
    end

    it "calculates total_rounds correctly for 8 participants" do
      tournament = call_service(max_participants: 8)
      expect(tournament.total_rounds).to eq(3)
    end

    it "sets commission_rate to 3.5" do
      tournament = call_service
      expect(tournament.commission_rate).to eq(3.5)
    end

    it "resolves token by currency code when no token is given" do
      tournament = call_service(currency: "STRK")
      expect(tournament.token.code).to eq("STRK")
    end

    it "uses the provided token object directly" do
      tournament = call_service(token: token)
      expect(tournament.token).to eq(token)
    end

    context "when private_tournament is false" do
      it "creates a public tournament without an invite_code" do
        tournament = call_service(private_tournament: false)
        expect(tournament.private).to be(false)
        expect(tournament.invite_code).to be_nil
      end
    end

    context "when private_tournament is true" do
      it "creates a private tournament" do
        tournament = call_service(private_tournament: true)
        expect(tournament.private).to be(true)
      end

      it "generates an 8-character uppercase alphanumeric invite_code" do
        tournament = call_service(private_tournament: true)
        expect(tournament.invite_code).to match(/\A[A-Z0-9]{8}\z/)
      end

      it "persists the invite_code" do
        tournament = call_service(private_tournament: true)
        expect(tournament.reload.invite_code).to be_present
      end
    end

    context "when user is banned" do
      it "raises BaseValidator::ValidationError" do
        user.update!(banned: true)
        expect { call_service }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when user trust score is too low" do
      it "raises BaseValidator::ValidationError" do
        user.update!(trust_score: 20)
        expect { call_service }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when game is inactive" do
      it "raises BaseValidator::ValidationError" do
        game.update!(active: false)
        expect { call_service }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when token is not found" do
      it "raises BaseValidator::ValidationError" do
        expect {
          call_service(currency: "NONEXISTENT")
        }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when max_participants is not an allowed size" do
      it "raises BaseValidator::ValidationError for size 3" do
        expect { call_service(max_participants: 3) }.to raise_error(BaseValidator::ValidationError)
      end

      it "raises BaseValidator::ValidationError for size 5" do
        expect { call_service(max_participants: 5) }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when entry_fee_wei is zero" do
      it "raises BaseValidator::ValidationError" do
        expect { call_service(entry_fee_wei: "0") }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "when prize_pool_model is invalid" do
      it "raises BaseValidator::ValidationError" do
        expect { call_service(prize_pool_model: "winner_takes_all") }.to raise_error(BaseValidator::ValidationError)
      end
    end

    context "broadcast behavior" do
      it "calls broadcast_lobby_prepend on the created tournament" do
        allow_any_instance_of(Tournament).to receive(:broadcast_lobby_prepend)

        expect_any_instance_of(Tournament).to receive(:broadcast_lobby_prepend)
        call_service
      end

      it "does not call broadcast_prepend_to when the tournament is private" do
        # TournamentBroadcastable#broadcast_lobby_prepend returns early when private? is true,
        # so broadcast_prepend_to must never be invoked.
        expect_any_instance_of(Tournament).not_to receive(:broadcast_prepend_to) # rubocop:disable RSpec/AnyInstance
        call_service(private_tournament: true)
      end
    end
  end
end
