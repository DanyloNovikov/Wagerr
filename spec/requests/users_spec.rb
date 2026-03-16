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

      it "includes trust_score" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]["trust_score"]).to be_present
      end

      it "includes display_name" do
        get me_path, headers: auth_headers_for(user), as: :json

        json = response.parsed_body
        expect(json["user"]["display_name"]).to be_present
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

      it "returns 422 for a nickname that is too short" do
        patch me_path,
          params: { nickname: "A" },
          headers: auth_headers_for(user),
          as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "returns 422 for a nickname that is too long" do
        patch me_path,
          params: { nickname: "A" * 31 },
          headers: auth_headers_for(user),
          as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end

      it "allows clearing the nickname with a blank string" do
        user.update!(nickname: "OldNick")
        patch me_path,
          params: { nickname: "" },
          headers: auth_headers_for(user),
          as: :json

        expect(response).to have_http_status(:ok)
        expect(user.reload.nickname).to eq("")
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

        it "updates an existing game setting" do
          user.user_game_settings.create!(game: game, default_in_game_name: "OldHandle")

          patch me_path,
            params: { nickname: user.nickname, game_defaults: { game.slug => "NewHandle" } },
            headers: auth_headers_for(user),
            as: :json

          expect(user.user_game_settings.find_by(game: game).default_in_game_name).to eq("NewHandle")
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

      context "when the user has losses and draws" do
        before do
          match1 = create(:match, game: game, status: "verified")
          create(:match_player, match: match1, user: user, result: "loss")
          match2 = create(:match, game: game, status: "verified")
          create(:match_player, match: match2, user: user, result: "draw")
        end

        it "counts losses and draws correctly" do
          get me_game_stats_path, headers: auth_headers_for(user), as: :json

          json = response.parsed_body
          stat = json["game_stats"].find { |s| s["game_slug"] == game.slug }
          expect(stat["losses"]).to eq(1)
          expect(stat["draws"]).to eq(1)
        end
      end

      context "when the user has matches in multiple games" do
        let(:game2) { create(:game) }

        before do
          m1 = create(:match, game: game, status: "verified")
          create(:match_player, match: m1, user: user, result: "win")
          m2 = create(:match, game: game2, status: "verified")
          create(:match_player, match: m2, user: user, result: "loss")
        end

        it "returns stats for each game" do
          get me_game_stats_path, headers: auth_headers_for(user), as: :json

          json = response.parsed_body
          slugs = json["game_stats"].map { |s| s["game_slug"] }
          expect(slugs).to contain_exactly(game.slug, game2.slug)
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
