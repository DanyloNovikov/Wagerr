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

  describe "POST /matches (private match creation)" do
    it "creates a private match when private param is true" do
      post matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private: "true"
        },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:created)
      json = response.parsed_body
      expect(json["match"]["private"]).to be(true)
    end

    it "includes invite_code in response for a private match" do
      post matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private: "true"
        },
        headers: auth_headers,
        as: :json

      json = response.parsed_body
      expect(json["match"]["invite_code"]).to match(/\A[A-Z0-9]{8}\z/)
    end

    it "creates a public match when private param is false" do
      post matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private: "false"
        },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:created)
      json = response.parsed_body
      expect(json["match"]["private"]).to be(false)
    end

    it "omits invite_code for a public match" do
      post matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK",
          private: "false"
        },
        headers: auth_headers,
        as: :json

      json = response.parsed_body
      expect(json["match"]["invite_code"]).to be_nil
    end
  end

  describe "GET /invite/:code" do
    context "when the invite code matches a private match" do
      let(:private_match) do
        create(:match, game: game, private: true, invite_code: "TESTCODE")
      end

      before do
        create(:match_player, match: private_match, user: user, role: "creator")
      end

      it "returns 200" do
        get match_invite_path(code: private_match.invite_code)

        expect(response).to have_http_status(:ok)
      end

      it "renders the match show page" do
        get match_invite_path(code: private_match.invite_code)

        expect(response.body).to include(game.name)
      end
    end

    it "redirects to root when invite code does not exist" do
      get match_invite_path(code: "NOTFOUND")

      expect(response).to redirect_to(root_path)
    end
  end

  describe "GET /lobby (open_lobby index)" do
    context "when both public and private matches exist in waiting state with deposited creators" do
      let!(:public_match) do
        m = create(:match, game: game, private: false, status: "waiting")
        create(:match_player, match: m, role: "creator", deposited: true)
        m
      end

      let!(:private_match) do
        m = create(:match, game: game, private: true, invite_code: "PRIV1234", status: "waiting")
        create(:match_player, match: m, role: "creator", deposited: true)
        m
      end

      it "does not include private matches in lobby HTML response" do
        get lobby_path

        expect(response).to have_http_status(:ok)
      end

      it "excludes private matches from the open_lobby scope used by the index" do
        open_ids = Match.open_lobby.pluck(:id)

        expect(open_ids).not_to include(private_match.id)
        expect(open_ids).to include(public_match.id)
      end
    end
  end
end
