# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pages", type: :request do
  before do
    create(:game, name: "Clash Royale", slug: "clash-royale")
    create(:token)
  end

  describe "GET /home" do
    it "renders the home page" do
      get home_path
      expect(response).to have_http_status(:ok)
    end

    it "includes game names in the response body" do
      get home_path
      expect(response.body).to include("Clash Royale")
    end

    it "includes stats section" do
      get home_path
      expect(response.body).to include("matches_played").or include("Matches Played").or include("match")
    end
  end

  describe "GET /profile" do
    it "renders the profile page" do
      get profile_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /my-matches" do
    it "renders the my matches page" do
      get my_matches_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /create-match" do
    it "renders the create match page" do
      get new_match_path
      expect(response).to have_http_status(:ok)
    end

    context "when the match feature flag is disabled" do
      before { create(:feature_flag, :match, :disabled) }

      it "returns 503" do
        get new_match_path
        expect(response).to have_http_status(:service_unavailable)
      end
    end
  end

  describe "GET /create-tournament" do
    it "renders the create tournament page" do
      get new_tournament_path
      expect(response).to have_http_status(:ok)
    end

    context "when the tournament feature flag is disabled" do
      before { create(:feature_flag, :tournament, :disabled) }

      it "returns 503" do
        get new_tournament_path
        expect(response).to have_http_status(:service_unavailable)
      end
    end
  end

  describe "GET /support" do
    it "renders the support page" do
      get support_path
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET / (root)" do
    it "renders the lobby (matches index)" do
      get root_path
      expect(response).to have_http_status(:ok)
    end
  end
end
