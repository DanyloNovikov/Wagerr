# frozen_string_literal: true

require "rails_helper"


RSpec.describe GameApi::PlayerLookup do
  let(:chess_provider) { create(:provider, :chess_com, active: true) }
  let(:supercell_provider) { create(:provider, :supercell, active: true) }

  let(:chess_game) { create(:game, provider: chess_provider, api_type: "chess_com") }
  let(:cr_game) do
    create(:game, slug: "clash-royale", name: "Clash Royale",
      provider: supercell_provider, api_type: "supercell")
  end

  describe "#exists?" do
    context "with a chess_com provider" do
      subject(:lookup) { described_class.new(chess_game) }

      context "when the player exists on Chess.com" do
        before { stub_chess_com_client(player_exists: true) }

        it "returns true" do
          expect(lookup.exists?("magnus")).to be(true)
        end

        it "normalizes the username to lowercase before querying" do
          client = stub_chess_com_client(player_exists: true)
          expect(client).to receive(:player_exists?).with("magnus")
          lookup.exists?("MAGNUS")
        end
      end

      context "when the player does not exist on Chess.com" do
        before { stub_chess_com_client(player_exists: false) }

        it "returns false" do
          expect(lookup.exists?("nonexistent_player")).to be(false)
        end
      end

      context "when the Chess.com API raises Faraday::ConnectionFailed" do
        before { stub_chess_com_client(raise_error: Faraday::ConnectionFailed.new("refused")) }

        it "returns true (fail-open policy: don't block match creation)" do
          expect(lookup.exists?("magnus")).to be(true)
        end
      end

      context "when the Chess.com API raises Faraday::TimeoutError" do
        before { stub_chess_com_client(raise_error: Faraday::TimeoutError.new("timeout")) }

        it "returns true (fail-open)" do
          expect(lookup.exists?("magnus")).to be(true)
        end
      end
    end

    context "with a supercell provider" do
      subject(:lookup) { described_class.new(cr_game) }

      context "when the player exists" do
        before { stub_supercell_client(player_exists: true) }

        it "returns true" do
          expect(lookup.exists?("#ABC123")).to be(true)
        end

        it "normalizes the tag (prepends # and upcases) before querying" do
          client = stub_supercell_client(player_exists: true)
          expect(client).to receive(:player_exists?).with("#ABC123")
          lookup.exists?("abc123")
        end
      end

      context "when the player does not exist" do
        before { stub_supercell_client(player_exists: false) }

        it "returns false" do
          expect(lookup.exists?("#NOTEXIST")).to be(false)
        end
      end

      context "when the Supercell API raises Faraday::ConnectionFailed" do
        before { stub_supercell_client(raise_error: Faraday::ConnectionFailed.new("refused")) }

        it "returns true (fail-open policy)" do
          expect(lookup.exists?("#ABC123")).to be(true)
        end
      end
    end

    context "when the provider is inactive" do
      subject(:lookup) { described_class.new(game_with_inactive_provider) }

      let(:inactive_provider) { create(:provider, :chess_com, active: false) }
      let(:game_with_inactive_provider) { create(:game, provider: inactive_provider, api_type: "chess_com") }


      it "returns true without calling the API" do
        expect(ApiClients::ChessCom).not_to receive(:new)
        expect(lookup.exists?("magnus")).to be(true)
      end
    end

    context "when the game has no provider" do
      subject(:lookup) { described_class.new(game_without_provider) }

      let(:game_without_provider) { create(:game, provider: nil, api_type: "chess_com") }


      it "returns true without calling any API" do
        expect(ApiClients::ChessCom).not_to receive(:new)
        expect(lookup.exists?("magnus")).to be(true)
      end
    end

    context "when provider_type is unknown" do
      subject(:lookup) { described_class.new(unknown_game) }

      let(:unknown_provider) do
        create(:provider, provider_type: "future_game_api", base_url: "https://example.com",
          active: true, api_key: nil)
      end
      let(:unknown_game) { create(:game, provider: unknown_provider, api_type: "other") }


      it "returns true (no client for this type)" do
        expect(lookup.exists?("anyname")).to be(true)
      end
    end
  end

  describe "#fetch_profile" do
    context "with a chess_com provider" do
      subject(:lookup) { described_class.new(chess_game) }

      let(:profile_data) do
        { username: "magnus", avatar: "https://images.chess.com/avatar.png",
          country: "NO", ratings: { blitz: 3200 } }
      end

      context "when the profile is found" do
        before { stub_chess_com_client(profile: profile_data) }

        it "returns the profile hash" do
          expect(lookup.fetch_profile("Magnus")).to eq(profile_data)
        end

        it "normalizes the username to lowercase before querying" do
          client = stub_chess_com_client(profile: profile_data)
          expect(client).to receive(:fetch_profile).with("magnus")
          lookup.fetch_profile("MAGNUS")
        end
      end

      context "when the Chess.com API returns nil (player not found)" do
        before { stub_chess_com_client(profile: nil) }

        it "returns nil" do
          expect(lookup.fetch_profile("nonexistent")).to be_nil
        end
      end

      context "when the Chess.com API raises Faraday::ConnectionFailed" do
        before { stub_chess_com_client(raise_error: Faraday::ConnectionFailed.new("refused")) }

        it "returns nil (fail-open, profile fetch is non-critical)" do
          expect(lookup.fetch_profile("magnus")).to be_nil
        end
      end

      context "when the Chess.com API raises Faraday::TimeoutError" do
        before { stub_chess_com_client(raise_error: Faraday::TimeoutError.new("timeout")) }

        it "returns nil" do
          expect(lookup.fetch_profile("magnus")).to be_nil
        end
      end
    end

    context "with a supercell provider" do
      subject(:lookup) { described_class.new(cr_game) }

      let(:profile_data) do
        { name: "CRPlayer", tag: "#ABC123", trophies: 8000, exp_level: 55 }
      end

      context "when the profile is found" do
        before { stub_supercell_client(profile: profile_data) }

        it "returns the profile hash" do
          expect(lookup.fetch_profile("#ABC123")).to eq(profile_data)
        end

        it "normalizes the tag before querying" do
          client = stub_supercell_client(profile: profile_data)
          expect(client).to receive(:fetch_profile).with("#ABC123")
          lookup.fetch_profile("abc123")
        end
      end

      context "when the Supercell API returns nil" do
        before { stub_supercell_client(profile: nil) }

        it "returns nil" do
          expect(lookup.fetch_profile("#UNKNOWN")).to be_nil
        end
      end

      context "when the Supercell API raises Faraday::ConnectionFailed" do
        before { stub_supercell_client(raise_error: Faraday::ConnectionFailed.new("refused")) }

        it "returns nil (fail-open)" do
          expect(lookup.fetch_profile("#ABC123")).to be_nil
        end
      end
    end

    context "when the provider is inactive" do
      subject(:lookup) { described_class.new(game_with_inactive_provider) }

      let(:inactive_provider) { create(:provider, :chess_com, active: false) }
      let(:game_with_inactive_provider) { create(:game, provider: inactive_provider, api_type: "chess_com") }


      it "returns nil without calling any API" do
        expect(ApiClients::ChessCom).not_to receive(:new)
        expect(lookup.fetch_profile("magnus")).to be_nil
      end
    end

    context "when the game has no provider" do
      subject(:lookup) { described_class.new(game_without_provider) }

      let(:game_without_provider) { create(:game, provider: nil) }


      it "returns nil without any API call" do
        expect(lookup.fetch_profile("anyname")).to be_nil
      end
    end

    context "with a supercell provider and TimeoutError" do
      subject(:lookup) { described_class.new(cr_game) }

      before { stub_supercell_client(raise_error: Faraday::TimeoutError.new("timeout")) }

      it "returns nil (fail-open)" do
        expect(lookup.fetch_profile("#ABC123")).to be_nil
      end
    end

    context "with unknown provider_type" do
      subject(:lookup) { described_class.new(unknown_game) }

      let(:unknown_provider) { create(:provider, provider_type: "future_api", base_url: "https://example.com", active: true) }
      let(:unknown_game) { create(:game, provider: unknown_provider) }

      it "returns nil" do
        expect(lookup.fetch_profile("anyname")).to be_nil
      end
    end
  end

  describe "PlayerNotFound" do
    it "is a subclass of StandardError" do
      expect(described_class::PlayerNotFound.ancestors).to include(StandardError)
    end
  end

  describe "logging on API errors" do
    subject(:lookup) { described_class.new(chess_game) }

    before { stub_chess_com_client(raise_error: Faraday::ConnectionFailed.new("refused")) }

    it "logs a warning on exists? failure" do
      expect(Rails.logger).to receive(:warn).with(/PlayerLookup.*API error/)
      lookup.exists?("magnus")
    end

    it "logs a warning on fetch_profile failure" do
      expect(Rails.logger).to receive(:warn).with(/PlayerLookup.*Profile fetch error/)
      lookup.fetch_profile("magnus")
    end
  end
end
