# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Tournaments", type: :request do
  let(:user) { create(:user) }
  let(:game) { create(:game) }
  let!(:token) { create(:token) }
  let(:auth_headers) { auth_headers_for(user) }

  describe "GET /tournaments" do
    it "returns 200 for HTML request" do
      get tournaments_path
      expect(response).to have_http_status(:ok)
    end

    it "returns JSON list of open tournaments" do
      create(:tournament, :registration, game: game, private: false)

      get tournaments_path, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["tournaments"]).to be_an(Array)
      expect(json["tournaments"].length).to eq(1)
    end

    it "excludes private tournaments from the JSON response" do
      create(:tournament, :registration, :private, game: game)

      get tournaments_path, as: :json

      json = response.parsed_body
      expect(json["tournaments"]).to be_empty
    end

    it "excludes non-registration tournaments from the JSON response" do
      create(:tournament, :in_progress, game: game, private: false)

      get tournaments_path, as: :json

      json = response.parsed_body
      expect(json["tournaments"]).to be_empty
    end

    context "with game filter" do
      let(:other_game) { create(:game) }

      it "filters tournaments by game slug" do
        matching = create(:tournament, :registration, game: game, private: false)
        create(:tournament, :registration, game: other_game, private: false)

        get tournaments_path, params: { game: game.slug }, as: :json

        json = response.parsed_body
        ids = json["tournaments"].map { |t| t["id"] }
        expect(ids).to eq([ matching.id ])
      end
    end

    context "with cursor pagination" do
      it "paginates using cursor param" do
        tournaments = 3.times.map { create(:tournament, :registration, game: game, private: false) }
        cursor_id = tournaments.last.id + 1

        get tournaments_path, params: { cursor: cursor_id }, as: :json

        json = response.parsed_body
        ids = json["tournaments"].map { |t| t["id"] }
        expect(ids).to all(be < cursor_id)
      end
    end
  end

  describe "GET /tournaments/:id" do
    it "returns 200 for an existing tournament" do
      tournament = create(:tournament, game: game)
      get tournament_path(tournament)
      expect(response).to have_http_status(:ok)
    end

    it "redirects to root for a nonexistent tournament (HTML)" do
      get "/tournaments/nonexistent-slug-abc123"
      expect(response).to redirect_to(root_path)
    end

    it "redirects for a private tournament" do
      private_tournament = create(:tournament, :registration, :private, game: game)
      get tournament_path(private_tournament)
      expect(response).to redirect_to(root_path)
    end
  end

  describe "GET /tournament-invite/:code" do
    context "when the code matches a private tournament" do
      let(:tournament) { create(:tournament, :registration, :private, game: game) }

      it "returns 200" do
        get tournament_invite_path(code: tournament.invite_code)
        expect(response).to have_http_status(:ok)
      end
    end

    context "when the code matches a public tournament (not found)" do
      it "redirects to root" do
        create(:tournament, :registration, game: game, private: false)
        get tournament_invite_path(code: "NOTFOUND")
        expect(response).to redirect_to(root_path)
      end
    end

    context "when the code is malformed (not 8 uppercase alphanumeric chars)" do
      it "redirects to root for lowercase code" do
        get tournament_invite_path(code: "abcd1234")
        expect(response).to redirect_to(root_path)
      end

      it "redirects to root for short code" do
        get tournament_invite_path(code: "SHORT")
        expect(response).to redirect_to(root_path)
      end

      it "redirects to root for code with special characters" do
        get tournament_invite_path(code: "ABCD-123")
        expect(response).to redirect_to(root_path)
      end
    end

    context "when no tournament has that invite_code" do
      it "redirects to root for a valid-format but nonexistent code" do
        get tournament_invite_path(code: "ZZZZZZZZ")
        expect(response).to redirect_to(root_path)
      end
    end
  end

  describe "POST /tournaments/validate" do
    let(:valid_params) do
      {
        game_slug: game.slug,
        title: "Spring Cup",
        max_participants: 4,
        entry_fee_wei: "100000000000000000",
        prize_pool_model: "per_match",
        currency: "STRK"
      }
    end

    it "returns valid: true for a valid payload" do
      post validate_tournaments_path, params: valid_params, headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["valid"]).to be(true)
    end

    it "includes the token in the response" do
      post validate_tournaments_path, params: valid_params, headers: auth_headers, as: :json

      json = response.parsed_body
      expect(json["token"]).to be_present
    end

    it "returns 401 without authentication" do
      post validate_tournaments_path, params: valid_params, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 422 for an invalid max_participants value" do
      post validate_tournaments_path,
           params: valid_params.merge(max_participants: 3),
           headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      json = response.parsed_body
      expect(json["errors"]).to be_present
    end

    it "returns 422 for an inactive game" do
      game.update!(active: false)
      post validate_tournaments_path, params: valid_params, headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "POST /tournaments" do
    let(:valid_params) do
      {
        game_slug: game.slug,
        title: "Grand Prix",
        max_participants: 4,
        entry_fee_wei: "100000000000000000",
        prize_pool_model: "per_match",
        currency: "STRK"
      }
    end

    it "creates a tournament and returns 201" do
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      expect(response).to have_http_status(:created)
    end

    it "returns the tournament JSON with status registration" do
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      json = response.parsed_body
      expect(json["tournament"]["status"]).to eq("registration")
    end

    it "sets the creator to the authenticated user" do
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      json = response.parsed_body
      expect(json["tournament"]["creator"]["id"]).to eq(user.id)
    end

    it "creates a public tournament by default" do
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      json = response.parsed_body
      expect(json["tournament"]["private"]).to be(false)
    end

    it "returns slug in the response" do
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      json = response.parsed_body
      expect(json["tournament"]["slug"]).to be_present
      expect(json["tournament"]["slug"]).not_to include(".")
    end

    context "when private: true is sent" do
      it "creates a private tournament" do
        post tournaments_path,
             params: valid_params.merge(private: "true"),
             headers: auth_headers, as: :json

        json = response.parsed_body
        expect(json["tournament"]["private"]).to be(true)
      end

      it "includes invite_code in the response" do
        post tournaments_path,
             params: valid_params.merge(private: "true"),
             headers: auth_headers, as: :json

        json = response.parsed_body
        expect(json["tournament"]["invite_code"]).to match(/\A[A-Z0-9]{8}\z/)
      end
    end

    it "returns 401 without authentication" do
      post tournaments_path, params: valid_params, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 422 for validation failure (banned user)" do
      user.update!(banned: true)
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      json = response.parsed_body
      expect(json["errors"]).to be_present
    end

    it "returns 422 when game is not found (inactive game used)" do
      game.update!(active: false)
      post tournaments_path, params: valid_params, headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "feature flag: tournament creation" do
    context "when the tournament feature flag is disabled" do
      before { create(:feature_flag, :tournament, :disabled) }

      it "returns 503 for GET /tournaments/new" do
        get new_tournament_path

        expect(response).to have_http_status(:service_unavailable)
      end

      it "renders the feature_disabled template for GET /tournaments/new" do
        get new_tournament_path

        expect(response.body).to include("Tournament")
      end

      it "returns 503 for POST /tournaments with auth and valid params" do
        post tournaments_path,
             params: {
               game_slug: game.slug,
               title: "Blocked Cup",
               max_participants: 4,
               entry_fee_wei: "100000000000000000",
               prize_pool_model: "per_match",
               currency: "STRK"
             },
             headers: auth_headers,
             as: :json

        expect(response).to have_http_status(:service_unavailable)
      end

      it "returns 503 for POST /tournaments/validate with auth and valid params" do
        post validate_tournaments_path,
             params: {
               game_slug: game.slug,
               title: "Blocked Cup",
               max_participants: 4,
               entry_fee_wei: "100000000000000000",
               prize_pool_model: "per_match",
               currency: "STRK"
             },
             headers: auth_headers,
             as: :json

        expect(response).to have_http_status(:service_unavailable)
      end

      it "returns 503 for GET /tournaments (index is gated)" do
        get tournaments_path

        expect(response).to have_http_status(:service_unavailable)
      end

      it "still returns 200 for GET /tournaments/:id (show is not gated)" do
        tournament = create(:tournament, game: game)

        get tournament_path(tournament)

        expect(response).to have_http_status(:ok)
      end
    end

    context "when the tournament feature flag is enabled" do
      before { create(:feature_flag, :tournament) }

      it "returns 200 for GET /tournaments/new" do
        get new_tournament_path

        expect(response).to have_http_status(:ok)
      end
    end

    context "when no tournament feature flag record exists (default allow)" do
      it "returns 200 for GET /tournaments/new" do
        get new_tournament_path

        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe "POST /tournaments/:id/register" do
    let(:tournament) { create(:tournament, :registration, game: game) }

    it "registers the user and returns 200 with participant data" do
      post register_tournament_path(tournament),
           params: { in_game_name: "Player#999" },
           headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["participant"]["in_game_name"]).to eq("Player#999")
      expect(json["participant"]["user"]["id"]).to eq(user.id)
    end

    it "creates a TournamentParticipant record" do
      expect {
        post register_tournament_path(tournament),
             params: { in_game_name: "Player#999" },
             headers: auth_headers, as: :json
      }.to change(TournamentParticipant, :count).by(1)
    end

    it "returns 401 without authentication" do
      post register_tournament_path(tournament),
           params: { in_game_name: "Player#999" }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 422 when the tournament is not in registration status" do
      tournament = create(:tournament, :in_progress, game: game)
      post register_tournament_path(tournament),
           params: { in_game_name: "Player#999" },
           headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when user is already registered" do
      create(:tournament_participant, tournament: tournament, user: user)

      post register_tournament_path(tournament),
           params: { in_game_name: "Player#999" },
           headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      json = response.parsed_body
      expect(json["errors"]).to be_present
    end

    it "returns 422 when in_game_name is missing" do
      post register_tournament_path(tournament),
           params: { in_game_name: "" },
           headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 422 when user is banned" do
      user.update!(banned: true)
      post register_tournament_path(tournament),
           params: { in_game_name: "Player#999" },
           headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    context "when registration fills the tournament" do
      it "enqueues LockTournamentJob" do
        tournament = create(:tournament, :registration, game: game, max_participants: 4, total_rounds: 2)
        create_list(:tournament_participant, 3, tournament: tournament)

        expect {
          post register_tournament_path(tournament),
               params: { in_game_name: "Player#999" },
               headers: auth_headers, as: :json
        }.to have_enqueued_job(LockTournamentJob).with(tournament.id)
      end
    end
  end

  describe "POST /tournaments/:id/cancel" do
    let(:tournament) { create(:tournament, :registration, game: game, creator: user) }

    it "cancels the tournament when called by the creator" do
      post cancel_tournament_path(tournament), headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      json = response.parsed_body
      expect(json["status"]).to eq("cancelled")
    end

    it "transitions the tournament to cancelled in the database" do
      post cancel_tournament_path(tournament), headers: auth_headers, as: :json
      expect(tournament.reload).to be_cancelled
    end

    it "returns 401 without authentication" do
      post cancel_tournament_path(tournament), as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns 422 when a non-creator non-admin tries to cancel" do
      other_user = create(:user)

      post cancel_tournament_path(tournament),
           headers: auth_headers_for(other_user), as: :json

      expect(response).to have_http_status(:unprocessable_content)
      json = response.parsed_body
      expect(json["errors"]).to be_present
    end

    it "returns 422 when trying to cancel an in_progress tournament" do
      in_progress = create(:tournament, :in_progress, game: game, creator: user)
      post cancel_tournament_path(in_progress), headers: auth_headers, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 404 for a nonexistent tournament (JSON request)" do
      post cancel_tournament_path(id: "nonexistent-slug"), headers: auth_headers, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it "cancels a draft tournament" do
      draft = create(:tournament, game: game, creator: user, status: "draft")
      post cancel_tournament_path(draft), headers: auth_headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(draft.reload).to be_cancelled
    end
  end
end
