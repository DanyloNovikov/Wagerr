# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Matches", type: :request do
  let(:user) { create(:user) }
  let(:game) { create(:game) }
  let!(:strk_token) { create(:token) }
  let(:jwt_token) { Auth::TokenIssuer.new(user: user).call }
  let(:auth_headers) { { "Authorization" => "Bearer #{jwt_token}" } }

  describe "GET /lobby" do
    it "renders the lobby page" do
      get lobby_path

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /matches/:id" do
    it "renders a match detail page" do
      match = create(:match, game: game)
      create(:match_player, match: match, user: user)

      get match_path(match)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(game.name)
    end
  end

  describe "POST /matches" do
    it "creates a match with valid params" do
      post matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:created)
      json = response.parsed_body
      expect(json["match"]["status"]).to eq("waiting")
    end

    it "returns 401 without auth" do
      post matches_path, params: { game_slug: game.slug }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /matches/:id/join" do
    let(:creator) { create(:user) }
    let(:match) do
      m = create(:match, game: game)
      create(:match_player, match: m, user: creator, role: "creator", deposited: true)
      m
    end

    it "joins match as challenger" do
      post join_match_path(match),
        params: { in_game_name: "Challenger#456" },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["match"]["status"]).to eq("pending_deposits")
    end
  end
end
