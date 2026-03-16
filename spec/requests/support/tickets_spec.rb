# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Support::Tickets", type: :request do
  let(:user)         { create(:user) }
  let(:auth_headers) { auth_headers_for(user) }

  before do
    allow(ActionCable.server).to receive(:broadcast)
  end

  describe "GET /support/ticket" do
    context "without auth header" do
      it "returns 401 unauthorized" do
        get support_ticket_path, as: :json
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "when authenticated with an active open ticket" do
      let!(:ticket)  { create(:support_ticket, user: user, status: "open") }
      let!(:message) { create(:support_message, ticket: ticket, sender: user, body: "Hello.") }

      it "returns 200 OK" do
        get support_ticket_path, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
      end

      it "returns the ticket serialized with messages" do
        get support_ticket_path, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["id"]).to eq(ticket.id)
        expect(json["status"]).to eq("open")
        expect(json["messages"]).to be_an(Array)
        expect(json["messages"].first["body"]).to eq("Hello.")
      end
    end

    context "when authenticated with an in_progress ticket" do
      let!(:ticket) { create(:support_ticket, user: user, status: "in_progress") }

      it "returns the active in_progress ticket directly" do
        get support_ticket_path, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["id"]).to eq(ticket.id)
        expect(json["status"]).to eq("in_progress")
      end
    end

    context "when authenticated but no active ticket — user has a past closed ticket" do
      let!(:closed_ticket) { create(:support_ticket, user: user, status: "closed") }

      it "returns 200 OK" do
        get support_ticket_path, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
      end

      it "returns the last ticket nested under a ticket key" do
        get support_ticket_path, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["ticket"]["id"]).to eq(closed_ticket.id)
        expect(json["ticket"]["status"]).to eq("closed")
      end
    end

    context "when authenticated with a resolved ticket (not active)" do
      let!(:resolved_ticket) { create(:support_ticket, user: user, status: "resolved") }

      it "returns the resolved ticket as last_ticket" do
        get support_ticket_path, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["ticket"]["id"]).to eq(resolved_ticket.id)
        expect(json["ticket"]["status"]).to eq("resolved")
      end
    end

    context "when authenticated with no tickets at all" do
      it "returns 200 OK" do
        get support_ticket_path, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
      end

      it "returns ticket: null" do
        get support_ticket_path, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["ticket"]).to be_nil
      end
    end
  end

  describe "POST /support/ticket" do
    let(:valid_params) do
      { subject: "Game API verification failed", body: "My match result was not verified." }
    end

    context "without auth header" do
      it "returns 401 unauthorized" do
        post support_ticket_path, params: valid_params, as: :json
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "when authenticated with valid params" do
      it "returns 201 created" do
        post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        expect(response).to have_http_status(:created)
      end

      it "creates a new Support::Ticket" do
        expect {
          post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        }.to change(Support::Ticket, :count).by(1)
      end

      it "creates an initial Support::Message" do
        expect {
          post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        }.to change(Support::Message, :count).by(1)
      end

      it "returns the serialized ticket with subject, status and messages" do
        post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["subject"]).to eq("Game API verification failed")
        expect(json["status"]).to eq("open")
        expect(json["messages"]).to be_an(Array)
        expect(json["messages"].first["body"]).to eq("My match result was not verified.")
      end

      it "broadcasts a new_ticket event to the support_admin channel" do
        post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_admin", hash_including(type: "new_ticket"))
      end
    end

    context "when authenticated with a match_id the user participates in" do
      let(:game)  { create(:game) }
      let(:token) { create(:token) }
      let!(:match) do
        m = create(:match, game: game, token: token)
        create(:match_player, match: m, user: user, role: "creator")
        m
      end

      it "returns 201 created" do
        post support_ticket_path,
          params: valid_params.merge(match_id: match.id),
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:created)
      end

      it "serializes the match_id in the response" do
        post support_ticket_path,
          params: valid_params.merge(match_id: match.id),
          headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["match_id"]).to eq(match.id)
      end
    end

    context "when user already has an active ticket" do
      before { create(:support_ticket, user: user, status: "open") }

      it "returns 422 unprocessable entity" do
        post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "returns an errors hash in the response body" do
        post support_ticket_path, params: valid_params, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["errors"]).to be_present
      end
    end

    context "when subject is blank" do
      it "returns 422 unprocessable entity" do
        post support_ticket_path,
          params: { subject: "", body: "Some body." },
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "returns a subject error" do
        post support_ticket_path,
          params: { subject: "", body: "Some body." },
          headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["errors"]["subject"]).to be_present
      end
    end

    context "when subject is too short" do
      it "returns 422 unprocessable entity" do
        post support_ticket_path,
          params: { subject: "Hi", body: "Some body." },
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "when match_id references a non-existent match" do
      it "returns 422 unprocessable entity" do
        post support_ticket_path,
          params: { subject: "Help please", body: "Something wrong.", match_id: 999_999 },
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "when body is blank" do
      it "returns 422 unprocessable entity" do
        post support_ticket_path,
          params: { subject: "No body ticket", body: "" },
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe "POST /support/ticket/close" do
    let!(:ticket) { create(:support_ticket, user: user, status: "open") }

    context "without auth header" do
      it "returns 401 unauthorized" do
        post close_support_ticket_path, params: { id: ticket.id }, as: :json
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "when authenticated and ticket is open (passed via params[:id])" do
      it "returns 200 OK" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
      end

      it "transitions the ticket to closed" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ticket.reload).to be_closed
      end

      it "returns the new status in the response body" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["status"]).to eq("closed")
      end

      it "broadcasts a status_change event to the ticket channel" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_ticket_#{ticket.id}", hash_including(type: "status_change", status: "closed"))
      end

      it "broadcasts a status_change event to the admin channel" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_admin", hash_including(type: "status_change"))
      end
    end

    context "when closing via fallback to active ticket (no explicit id)" do
      it "closes the user's active ticket" do
        post close_support_ticket_path, headers: auth_headers, as: :json
        expect(ticket.reload).to be_closed
      end
    end

    context "when the ticket id belongs to another user" do
      let(:other_user)    { create(:user) }
      let!(:other_ticket) { create(:support_ticket, user: other_user, status: "open") }

      it "returns 404 not found" do
        post close_support_ticket_path,
          params: { id: other_ticket.id },
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:not_found)
      end
    end

    context "when the ticket is already closed" do
      let!(:ticket) { create(:support_ticket, user: user, status: "closed") }

      it "returns 422 unprocessable entity" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "when the ticket is in_progress" do
      let!(:ticket) { create(:support_ticket, user: user, status: "in_progress") }

      it "transitions to closed" do
        post close_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
        expect(ticket.reload).to be_closed
      end
    end
  end

  describe "POST /support/ticket/reopen" do
    let!(:ticket) { create(:support_ticket, user: user, status: "closed") }

    context "without auth header" do
      it "returns 401 unauthorized" do
        post reopen_support_ticket_path, params: { id: ticket.id }, as: :json
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context "when authenticated and ticket is closed (passed via params[:id])" do
      it "returns 200 OK" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
      end

      it "transitions the ticket back to open" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ticket.reload).to be_open
      end

      it "returns the new status in the response body" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        json = response.parsed_body
        expect(json["status"]).to eq("open")
      end

      it "broadcasts a status_change event to the ticket channel" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_ticket_#{ticket.id}", hash_including(type: "status_change", status: "open"))
      end

      it "broadcasts a status_change event to the admin channel" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ActionCable.server).to have_received(:broadcast)
          .with("support_admin", hash_including(type: "status_change"))
      end
    end

    context "when ticket is resolved" do
      let!(:ticket) { create(:support_ticket, user: user, status: "resolved") }

      it "transitions the ticket back to open" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(ticket.reload).to be_open
      end
    end

    context "when the ticket is already open" do
      let!(:ticket) { create(:support_ticket, user: user, status: "open") }

      it "returns 422 unprocessable entity" do
        post reopen_support_ticket_path, params: { id: ticket.id }, headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    context "when the ticket id belongs to another user" do
      let(:other_user)    { create(:user) }
      let!(:other_ticket) { create(:support_ticket, user: other_user, status: "closed") }

      it "returns 404 not found" do
        post reopen_support_ticket_path,
          params: { id: other_ticket.id },
          headers: auth_headers, as: :json
        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
