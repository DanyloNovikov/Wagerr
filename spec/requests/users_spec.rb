# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Users", type: :request do
  let(:user) { create(:user) }
  let(:game) { create(:game) }

  describe "GET /me" do
    context "when authenticated" do
      it "returns 200 with user data" do
        get me_path, headers: auth_headers_for(user), as: :json

        expect(response).to have_http_status(:ok)
      end

      it "returns the user's id" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]["id"]).to eq(user.id)
      end

      it "returns the user's starknet_address" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]["starknet_address"]).to eq(user.starknet_address)
      end

      it "returns the user's nickname" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]["nickname"]).to eq(user.nickname)
      end

      it "includes game_defaults in the response" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]).to have_key("game_defaults")
      end

      it "includes win/loss/draw counters" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]).to include("matches_won", "matches_lost", "matches_drawn")
      end
    end

    context "when unauthenticated" do
      it "returns 401" do
        get me_path, as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "PATCH /me" do
    context "when authenticated" do
      it "returns 200" do
        patch me_path,
          params: { nickname: "CoolPlayer" },
          headers: auth_headers_for(user),
          as: :json

        expect(response).to have_http_status(:ok)
      end

      it "updates the nickname" do
        patch me_path,
          params: { nickname: "CoolPlayer" },
          headers: auth_headers_for(user),
          as: :json

        json = response.parsed_body
        expect(json["user"]["nickname"]).to eq("CoolPlayer")
      end

      it "persists the nickname change" do
        patch me_path,
          params: { nickname: "CoolPlayer" },
          headers: auth_headers_for(user),
          as: :json

        expect(user.reload.nickname).to eq("CoolPlayer")
      end

      context "with game_defaults param" do
        it "creates a new user game setting" do
          expect {
            patch me_path,
              params: { nickname: user.nickname, game_defaults: { game.slug => "MyChessHandle" } },
              headers: auth_headers_for(user),
              as: :json
          }.to change { user.user_game_settings.count }.by(1)
        end

        it "returns the updated game default in the response" do
          patch me_path,
            params: { nickname: user.nickname, game_defaults: { game.slug => "MyChessHandle" } },
            headers: auth_headers_for(user),
            as: :json

          json = response.parsed_body
          expect(json["user"]["game_defaults"][game.slug]).to eq("MyChessHandle")
        end

        it "removes a game setting when the name is blank" do
          user.user_game_settings.create!(game: game, default_in_game_name: "OldHandle")

          patch me_path,
            params: { nickname: user.nickname, game_defaults: { game.slug => "" } },
            headers: auth_headers_for(user),
            as: :json

          expect(user.user_game_settings.reload.count).to eq(0)
        end

        it "ignores an unknown game slug" do
          expect {
            patch me_path,
              params: { nickname: user.nickname, game_defaults: { "no-such-game" => "SomeName" } },
              headers: auth_headers_for(user),
              as: :json
          }.not_to change { user.user_game_settings.count }
        end
      end
    end

    context "when unauthenticated" do
      it "returns 401" do
        patch me_path, params: { nickname: "Hacker" }, as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "GET /me/game-stats" do
    context "when authenticated" do
      it "returns 200" do
        get me_game_stats_path, headers: auth_headers_for(user), as: :json

        expect(response).to have_http_status(:ok)
      end

      it "returns an empty array when the user has no completed matches" do
        get me_game_stats_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["game_stats"]).to eq([])
      end

      context "when the user has played matches with results" do
        before do
          match = create(:match, game: game, status: "verified")
          create(:match_player, match: match, user: user, result: "win")
        end

        it "returns stats for the game" do
          get me_game_stats_path, headers: auth_headers_for(user), as: :json

          json = response.parsed_body
          expect(json["game_stats"].length).to eq(1)
        end

        it "includes the game_slug in the stat" do
          get me_game_stats_path, headers: auth_headers_for(user), as: :json

          json = response.parsed_body
          expect(json["game_stats"].first["game_slug"]).to eq(game.slug)
        end

        it "counts wins correctly" do
          get me_game_stats_path, headers: auth_headers_for(user), as: :json

          json = response.parsed_body
          expect(json["game_stats"].first["wins"]).to eq(1)
        end
      end
    end

    context "when unauthenticated" do
      it "returns 401" do
        get me_game_stats_path, as: :json

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
