# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Pages", type: :request do
  before do
    create(:game, name: "Clash Royale", slug: "clash-royale")
    create(:token)
  end

  describe "GET /" do
    it "renders the home page" do
      get root_path

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /profile" do
    it "renders the profile page" do
      get profile_path

      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /create-match" do
    it "renders the create match page" do
      get create_match_path

      expect(response).to have_http_status(:ok)
    end
  end
end
