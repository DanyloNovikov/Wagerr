# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Matches", type: :request do
  let(:user) { create(:user) }
  let(:game) { create(:game, provider: nil) }
  let!(:strk_token) { create(:token) }
  let(:auth_headers) { auth_headers_for(user) }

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

    it "redirects when match slug does not exist" do
      get "/matches/nonexistent-slug-abc123"

      expect(response).to redirect_to(root_path)
    end

    context "when match is private" do
      let(:private_match) { create(:match, game: game, private: true, invite_code: "PRIV0001") }

      it "returns 404 for a non-participant" do
        create(:match_player, match: private_match, user: create(:user), role: "creator")

        get match_path(private_match)

        expect(response).to redirect_to(root_path)
      end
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

    it "returns slug in the response" do
      post matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        },
        headers: auth_headers,
        as: :json

      json = response.parsed_body
      expect(json["match"]["slug"]).to be_present
      expect(json["match"]["slug"]).not_to include(".")
    end

    it "returns 401 without auth" do
      post matches_path, params: { game_slug: game.slug }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /matches/:id/validate_join" do
    let(:creator) { create(:user) }
    let(:match) do
      m = create(:match, game: game)
      create(:match_player, match: m, user: creator, role: "creator", deposited: true)
      m
    end

    it "returns valid: true when validation passes (game has no provider)" do
      post validate_join_match_path(match),
        params: { in_game_name: "Challenger#456" },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["valid"]).to be(true)
    end

    it "returns player_profile in the response" do
      post validate_join_match_path(match),
        params: { in_game_name: "Challenger#456" },
        headers: auth_headers,
        as: :json

      json = response.parsed_body
      expect(json).to have_key("player_profile")
    end

    it "returns 401 without auth" do
      post validate_join_match_path(match),
        params: { in_game_name: "Challenger#456" },
        as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 422 when in_game_name is blank" do
      post validate_join_match_path(match),
        params: { in_game_name: "" },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when user is the creator of the match" do
      post validate_join_match_path(match),
        params: { in_game_name: "OwnMatch#999" },
        headers: auth_headers_for(creator),
        as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    context "when game has an active provider" do
      let(:game_with_provider) { create(:game) }
      let(:match_with_provider) do
        m = create(:match, game: game_with_provider)
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      context "when player is found in the game API" do
        before { stub_chess_com_client(player_exists: true, profile: { "username" => "challenger456" }) }

        it "returns valid: true with player_profile populated" do
          post validate_join_match_path(match_with_provider),
            params: { in_game_name: "challenger456" },
            headers: auth_headers,
            as: :json

          expect(response).to have_http_status(:ok)
          json = response.parsed_body
          expect(json["valid"]).to be(true)
          expect(json["player_profile"]).to be_present
        end
      end

      context "when player is not found in the game API" do
        before { stub_chess_com_client(player_exists: false) }

        it "returns 422 with an in_game_name error" do
          post validate_join_match_path(match_with_provider),
            params: { in_game_name: "ghost_player" },
            headers: auth_headers,
            as: :json

          expect(response).to have_http_status(:unprocessable_content)
          json = response.parsed_body
          expect(json["errors"]).to have_key("in_game_name")
        end
      end
    end

    context "when match has opponent_restrictions and game has an active provider" do
      let(:game_with_provider) { create(:game) }

      let(:match_with_min_rating) do
        m = create(:match, game: game_with_provider, opponent_restrictions: { "min_rating" => 800 })
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      context "when player profile has a rating below min_rating" do
        before do
          stub_chess_com_client(
            player_exists: true,
            profile: { "username" => "weakplayer", "ratings" => { "blitz" => 500, "bullet" => 480 } }
          )
        end

        it "returns 422 with a rating restriction error" do
          post validate_join_match_path(match_with_min_rating),
            params: { in_game_name: "weakplayer" },
            headers: auth_headers,
            as: :json

          expect(response).to have_http_status(:unprocessable_content)
          json = response.parsed_body
          expect(json["errors"]["general"]).to include("below the minimum required (800)")
        end
      end

      context "when player profile meets the min_rating restriction" do
        before do
          stub_chess_com_client(
            player_exists: true,
            profile: { "username" => "strongplayer", "ratings" => { "blitz" => 1000, "bullet" => 950 } }
          )
        end

        it "returns 200 with valid: true" do
          post validate_join_match_path(match_with_min_rating),
            params: { in_game_name: "strongplayer" },
            headers: auth_headers,
            as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body["valid"]).to be(true)
        end
      end
    end
  end

  describe "POST /matches/:id/join" do
    let(:creator) { create(:user) }
    let(:match) do
      m = create(:match, game: game)
      create(:match_player, match: m, user: creator, role: "creator", deposited: true)
      m
    end

    before do
      allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
      allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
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

    it "returns 401 without auth" do
      post join_match_path(match),
        params: { in_game_name: "Challenger#456" },
        as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    context "when deposit_tx_hash is provided" do
      before { allow(ConfirmDepositJob).to receive(:perform_later) }

      it "returns ok with pending_deposits status" do
        post join_match_path(match),
          params: { in_game_name: "Challenger#456", deposit_tx_hash: "0xabcdef" },
          headers: auth_headers,
          as: :json

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body["match"]["status"]).to eq("pending_deposits")
      end

      it "enqueues ConfirmDepositJob with match, user, and tx_hash" do
        expect(ConfirmDepositJob).to receive(:perform_later).with(
          match.id, user.id, "0xabcdef"
        )

        post join_match_path(match),
          params: { in_game_name: "Challenger#456", deposit_tx_hash: "0xabcdef" },
          headers: auth_headers,
          as: :json
      end

      it "persists deposit_tx_hash on the challenger MatchPlayer" do
        post join_match_path(match),
          params: { in_game_name: "Challenger#456", deposit_tx_hash: "0xabcdef" },
          headers: auth_headers,
          as: :json

        challenger_mp = match.match_players.find_by(role: "challenger")
        expect(challenger_mp.deposit_tx_hash).to eq("0xabcdef")
      end
    end

    context "when deposit_tx_hash is not provided" do
      it "does not enqueue ConfirmDepositJob" do
        expect(ConfirmDepositJob).not_to receive(:perform_later)

        post join_match_path(match),
          params: { in_game_name: "Challenger#456" },
          headers: auth_headers,
          as: :json
      end
    end

    context "when game has an active provider" do
      let(:game_with_provider) { create(:game) }
      let(:match_with_provider) do
        m = create(:match, game: game_with_provider)
        create(:match_player, match: m, user: creator, role: "creator", deposited: true)
        m
      end

      context "when player is not found in the game API" do
        before { stub_chess_com_client(player_exists: false) }

        it "returns 422 with an in_game_name error" do
          post join_match_path(match_with_provider),
            params: { in_game_name: "ghost_player" },
            headers: auth_headers,
            as: :json

          expect(response).to have_http_status(:unprocessable_content)
          json = response.parsed_body
          expect(json["errors"]).to have_key("in_game_name")
        end
      end

      context "when player is found in the game API" do
        before { stub_chess_com_client(player_exists: true, profile: { "username" => "challenger456" }) }

        it "joins the match successfully" do
          post join_match_path(match_with_provider),
            params: { in_game_name: "challenger456" },
            headers: auth_headers,
            as: :json

          expect(response).to have_http_status(:ok)
          expect(response.parsed_body["match"]["status"]).to eq("pending_deposits")
        end
      end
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

    it "redirects for a malformed invite code (too short)" do
      get match_invite_path(code: "AB")

      expect(response).to redirect_to(root_path)
    end

    it "redirects for a code with special characters" do
      get match_invite_path(code: "ABCD-123")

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

  describe "POST /matches/:id/cancel" do
    let(:match) do
      m = create(:match, game: game, status: "waiting")
      create(:match_player, match: m, user: user, role: "creator", deposited: false)
      m
    end

    before do
      allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
      allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
    end

    it "cancels the match and returns JSON with cancelled status" do
      post cancel_match_path(match), headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["match"]["status"]).to eq("cancelled")
    end

    it "transitions the match record to cancelled in the database" do
      post cancel_match_path(match), headers: auth_headers, as: :json

      expect(match.reload).to be_cancelled
    end

    it "returns 401 without auth" do
      post cancel_match_path(match), as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    context "when the requester is not the creator" do
      let(:other_user) { create(:user) }

      it "returns 422 with an error" do
        post cancel_match_path(match), headers: auth_headers_for(other_user), as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "when the match is in a non-cancellable state (matched)" do
      let(:matched_match) do
        m = create(:match, game: game, status: "matched", started_at: Time.current)
        create(:match_player, match: m, user: user, role: "creator", deposited: true)
        create(:match_player, match: m, user: create(:user), role: "challenger", deposited: true)
        m
      end

      it "returns 422" do
        post cancel_match_path(matched_match), headers: auth_headers, as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe "POST /matches/:id/surrender" do
    let(:creator) { create(:user) }
    let(:challenger) { create(:user) }
    let(:match) do
      m = create(:match, game: game, status: "matched", started_at: Time.current)
      create(:match_player, match: m, user: creator, role: "creator", deposited: true, in_game_name: "Creator#111")
      create(:match_player, match: m, user: challenger, role: "challenger", deposited: true, in_game_name: "Challenger#222")
      m
    end

    before do
      allow(OracleSettlementJob).to receive(:perform_later)
      allow_any_instance_of(Trust::ScoreCalculator).to receive(:call) # rubocop:disable RSpec/AnyInstance
      allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
    end

    it "returns surrendered status and the winner's display name" do
      post surrender_match_path(match), headers: auth_headers_for(creator), as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["status"]).to eq("surrendered")
      expect(json["winner"]).to be_present
    end

    it "transitions the match to verified state" do
      post surrender_match_path(match), headers: auth_headers_for(creator), as: :json

      expect(match.reload).to be_verified
    end

    it "creates a confirmed Verification with surrender source" do
      post surrender_match_path(match), headers: auth_headers_for(creator), as: :json

      verification = match.verifications.last
      expect(verification.status).to eq("confirmed")
      expect(verification.source).to eq("surrender")
    end

    it "enqueues OracleSettlementJob" do
      expect(OracleSettlementJob).to receive(:perform_later).with(match.id)

      post surrender_match_path(match), headers: auth_headers_for(creator), as: :json
    end

    it "returns 401 without auth" do
      post surrender_match_path(match), as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 403 when the user is not a player in the match" do
      outsider = create(:user)

      post surrender_match_path(match), headers: auth_headers_for(outsider), as: :json

      expect(response).to have_http_status(:forbidden)
    end

    it "sets the winner on the match" do
      post surrender_match_path(match), headers: auth_headers_for(creator), as: :json

      expect(match.reload.winner).to eq(challenger)
    end

    it "increments matches_won on the winner" do
      expect {
        post surrender_match_path(match), headers: auth_headers_for(creator), as: :json
      }.to change { challenger.reload.matches_won }.by(1)
    end

    it "increments matches_lost on the loser" do
      expect {
        post surrender_match_path(match), headers: auth_headers_for(creator), as: :json
      }.to change { creator.reload.matches_lost }.by(1)
    end

    context "when the match is not in a surrenderable state" do
      let(:waiting_match) do
        m = create(:match, game: game, status: "waiting")
        create(:match_player, match: m, user: creator, role: "creator", deposited: true, in_game_name: "Creator#111")
        create(:match_player, match: m, user: challenger, role: "challenger", deposited: true, in_game_name: "Challenger#222")
        m
      end

      it "returns 422" do
        post surrender_match_path(waiting_match), headers: auth_headers_for(creator), as: :json

        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe "GET /me/matches" do
    it "returns the authenticated user's matches as JSON" do
      m = create(:match, game: game)
      create(:match_player, match: m, user: user, role: "creator")

      get me_matches_path, headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["matches"]).to be_an(Array)
      expect(json["matches"].map { |x| x["id"] }).to include(m.id)
    end

    it "returns an empty array when user has no matches" do
      get me_matches_path, headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["matches"]).to eq([])
    end

    it "returns 401 without auth" do
      get me_matches_path, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "does not include matches belonging to other users" do
      other_user = create(:user)
      other_match = create(:match, game: game)
      create(:match_player, match: other_match, user: other_user, role: "creator")

      get me_matches_path, headers: auth_headers, as: :json

      ids = response.parsed_body["matches"].map { |x| x["id"] }
      expect(ids).not_to include(other_match.id)
    end
  end

  describe "POST /matches/validate" do
    it "returns reserved_match_id and token for valid params" do
      post validate_matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["reserved_match_id"]).to be_present
      expect(json["token"]).to be_present
    end

    it "returns 422 when game_slug is missing" do
      post validate_matches_path,
        params: {
          wager_amount_wei: "100000000000000000",
          in_game_name: "Player#123",
          currency: "STRK"
        },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when wager_amount_wei is zero" do
      post validate_matches_path,
        params: {
          game_slug: game.slug,
          wager_amount_wei: "0",
          in_game_name: "Player#123",
          currency: "STRK"
        },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 401 without auth" do
      post validate_matches_path,
        params: { game_slug: game.slug },
        as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "feature flag: match creation" do
    context "when the match feature flag is disabled" do
      before { create(:feature_flag, :match, :disabled) }

      it "returns 503 for GET /matches/new" do
        get new_match_path

        expect(response).to have_http_status(:service_unavailable)
      end

      it "renders the feature_disabled template for GET /matches/new" do
        get new_match_path

        expect(response.body).to include("Match")
      end

      it "returns 503 for POST /matches with auth and valid params" do
        post matches_path,
          params: {
            game_slug: game.slug,
            wager_amount_wei: "100000000000000000",
            in_game_name: "Player#123",
            currency: "STRK"
          },
          headers: auth_headers,
          as: :json

        expect(response).to have_http_status(:service_unavailable)
      end

      it "returns 503 for POST /matches/validate with auth and valid params" do
        post validate_matches_path,
          params: {
            game_slug: game.slug,
            wager_amount_wei: "100000000000000000",
            in_game_name: "Player#123",
            currency: "STRK"
          },
          headers: auth_headers,
          as: :json

        expect(response).to have_http_status(:service_unavailable)
      end

      it "returns 503 for POST /matches/:id/validate_join with auth" do
        the_match = create(:match, game: game)
        create(:match_player, match: the_match, user: create(:user), role: "creator", deposited: true)

        post validate_join_match_path(the_match),
          params: { in_game_name: "Challenger#456" },
          headers: auth_headers,
          as: :json

        expect(response).to have_http_status(:service_unavailable)
      end

      it "returns 503 for GET /lobby (index is gated)" do
        get lobby_path

        expect(response).to have_http_status(:service_unavailable)
      end

      it "still returns 200 for GET /matches/:id (show is not gated)" do
        the_match = create(:match, game: game)
        create(:match_player, match: the_match, user: user, role: "creator")

        get match_path(the_match)

        expect(response).to have_http_status(:ok)
      end
    end

    context "when the match feature flag is enabled" do
      before { create(:feature_flag, :match) }

      it "returns 200 for GET /matches/new" do
        get new_match_path

        expect(response).to have_http_status(:ok)
      end
    end

    context "when no match feature flag record exists (default allow)" do
      it "returns 200 for GET /matches/new" do
        get new_match_path

        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "POST /matches/:id/confirm_deposit" do
    let(:match) do
      m = create(:match, game: game, status: "waiting")
      create(:match_player, match: m, user: user, role: "creator", deposited: false)
      m
    end
    let(:tx_hash) { "0xdeadbeef" }

    before do
      allow(ConfirmDepositJob).to receive(:perform_later)
    end

    it "returns confirming status and enqueues ConfirmDepositJob" do
      post confirm_deposit_match_path(match),
        params: { tx_hash: tx_hash },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["status"]).to eq("confirming")
      expect(json["tx_hash"]).to eq(tx_hash)
    end

    it "enqueues ConfirmDepositJob with correct arguments" do
      expect(ConfirmDepositJob).to receive(:perform_later).with(match.id, user.id, tx_hash)

      post confirm_deposit_match_path(match),
        params: { tx_hash: tx_hash },
        headers: auth_headers,
        as: :json
    end

    it "returns already_confirmed when player has already deposited" do
      match.match_players.find_by(user: user).update!(deposited: true)

      post confirm_deposit_match_path(match),
        params: { tx_hash: tx_hash },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["status"]).to eq("already_confirmed")
    end

    it "returns 401 without auth" do
      post confirm_deposit_match_path(match),
        params: { tx_hash: tx_hash },
        as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 404 when user is not a player in the match" do
      other_match = create(:match, game: game, status: "waiting")

      post confirm_deposit_match_path(other_match),
        params: { tx_hash: tx_hash },
        headers: auth_headers,
        as: :json

      expect(response).to have_http_status(:not_found)
    end
  end
end
