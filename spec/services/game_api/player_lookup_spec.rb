# frozen_string_literal: true

require "rails_helper"

# ---------------------------------------------------------------------------
# Faraday stubbing strategy
#
# PlayerLookup delegates to ApiClients::ChessCom or ApiClients::Supercell.
# We stub with instance_double to control #player_exists? / #fetch_profile
# return values without touching HTTP.
# ---------------------------------------------------------------------------

RSpec.describe GameApi::PlayerLookup do
  # ---------------------------------------------------------------------------
  # Helpers
  # ---------------------------------------------------------------------------

  def stub_chess_com_client(player_exists: true, profile: nil, raise_error: nil)
    client = instance_double(ApiClients::ChessCom)

    if raise_error
      allow(client).to receive(:player_exists?).and_raise(raise_error)
      allow(client).to receive(:fetch_profile).and_raise(raise_error)
    else
      allow(client).to receive(:player_exists?).and_return(player_exists)
      allow(client).to receive(:fetch_profile).and_return(profile)
    end

    allow(ApiClients::ChessCom).to receive(:new).and_return(client)
    client
  end

  def stub_supercell_client(player_exists: true, profile: nil, raise_error: nil)
    client = instance_double(ApiClients::Supercell)

    if raise_error
      allow(client).to receive(:player_exists?).and_raise(raise_error)
      allow(client).to receive(:fetch_profile).and_raise(raise_error)
    else
      allow(client).to receive(:player_exists?).and_return(player_exists)
      allow(client).to receive(:fetch_profile).and_return(profile)
    end

    allow(ApiClients::Supercell).to receive(:new).and_return(client)
    client
  end

  # ---------------------------------------------------------------------------
  # Factories
  # ---------------------------------------------------------------------------
  let(:chess_provider) { create(:provider, :chess_com, active: true) }
  let(:supercell_provider) { create(:provider, :supercell, active: true) }

  let(:chess_game) { create(:game, provider: chess_provider, api_type: "chess_com") }
  let(:cr_game) do
    create(:game, slug: "clash-royale", name: "Clash Royale",
      provider: supercell_provider, api_type: "supercell")
  end

  # ===========================================================================
  # #exists?
  # ===========================================================================
  describe "#exists?" do
    # -------------------------------------------------------------------------
    # Chess.com provider
    # -------------------------------------------------------------------------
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

    # -------------------------------------------------------------------------
    # Supercell provider
    # -------------------------------------------------------------------------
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

    # -------------------------------------------------------------------------
    # Inactive provider → skip API call
    # -------------------------------------------------------------------------
    context "when the provider is inactive" do
      let(:inactive_provider) { create(:provider, :chess_com, active: false) }
      let(:game_with_inactive_provider) { create(:game, provider: inactive_provider, api_type: "chess_com") }
      subject(:lookup) { described_class.new(game_with_inactive_provider) }

      it "returns true without calling the API" do
        expect(ApiClients::ChessCom).not_to receive(:new)
        expect(lookup.exists?("magnus")).to be(true)
      end
    end

    # -------------------------------------------------------------------------
    # No provider at all
    # -------------------------------------------------------------------------
    context "when the game has no provider" do
      let(:game_without_provider) { create(:game, provider: nil, api_type: "chess_com") }
      subject(:lookup) { described_class.new(game_without_provider) }

      it "returns true without calling any API" do
        expect(ApiClients::ChessCom).not_to receive(:new)
        expect(lookup.exists?("magnus")).to be(true)
      end
    end

    # -------------------------------------------------------------------------
    # Unknown provider_type → returns true (safe default)
    # -------------------------------------------------------------------------
    context "when provider_type is unknown" do
      let(:unknown_provider) do
        create(:provider, provider_type: "future_game_api", base_url: "https://example.com",
          active: true, api_key: nil)
      end
      let(:unknown_game) { create(:game, provider: unknown_provider, api_type: "other") }
      subject(:lookup) { described_class.new(unknown_game) }

      it "returns true (no client for this type)" do
        expect(lookup.exists?("anyname")).to be(true)
      end
    end
  end

  # ===========================================================================
  # #fetch_profile
  # ===========================================================================
  describe "#fetch_profile" do
    # -------------------------------------------------------------------------
    # Chess.com
    # -------------------------------------------------------------------------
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

    # -------------------------------------------------------------------------
    # Supercell
    # -------------------------------------------------------------------------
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

    # -------------------------------------------------------------------------
    # Inactive provider
    # -------------------------------------------------------------------------
    context "when the provider is inactive" do
      let(:inactive_provider) { create(:provider, :chess_com, active: false) }
      let(:game_with_inactive_provider) { create(:game, provider: inactive_provider, api_type: "chess_com") }
      subject(:lookup) { described_class.new(game_with_inactive_provider) }

      it "returns nil without calling any API" do
        expect(ApiClients::ChessCom).not_to receive(:new)
        expect(lookup.fetch_profile("magnus")).to be_nil
      end
    end

    # -------------------------------------------------------------------------
    # No provider
    # -------------------------------------------------------------------------
    context "when the game has no provider" do
      let(:game_without_provider) { create(:game, provider: nil) }
      subject(:lookup) { described_class.new(game_without_provider) }

      it "returns nil without any API call" do
        expect(lookup.fetch_profile("anyname")).to be_nil
      end
    end
  end
end
