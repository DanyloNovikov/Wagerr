# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Prices", type: :request do
  describe "GET /prices" do
    let(:prices_data) { { "STRK" => { "usd" => 1.23 }, "ETH" => { "usd" => 2500.00 } } }

    before do
      allow(Prices::Fetcher).to receive(:call).and_return(prices_data)
    end

    it "returns 200" do
      get prices_path, as: :json

      expect(response).to have_http_status(:ok)
    end

    it "returns the prices hash from Prices::Fetcher" do
      get prices_path, as: :json

      json = response.parsed_body
      expect(json["STRK"]["usd"]).to eq(1.23)
    end

    it "includes all tokens returned by the fetcher" do
      get prices_path, as: :json

      json = response.parsed_body
      expect(json.keys).to contain_exactly("STRK", "ETH")
    end

    it "calls Prices::Fetcher.call exactly once" do
      expect(Prices::Fetcher).to receive(:call).once.and_return(prices_data)

      get prices_path, as: :json
    end

    context "when Prices::Fetcher returns an empty hash (e.g. upstream failure)" do
      before do
        allow(Prices::Fetcher).to receive(:call).and_return({})
      end

      it "returns 200 with an empty object" do
        get prices_path, as: :json

        expect(response).to have_http_status(:ok)
        expect(response.parsed_body).to eq({})
      end
    end

    it "returns JSON content type" do
      get prices_path, as: :json

      expect(response.content_type).to include("application/json")
    end

    it "does not require authentication" do
      get prices_path, as: :json

      expect(response).to have_http_status(:ok)
    end

    context "when Prices::Fetcher raises an error" do
      before do
        allow(Prices::Fetcher).to receive(:call).and_raise(StandardError, "CoinGecko down")
      end

      it "raises the error (no rescue in controller)" do
        expect { get prices_path, as: :json }.to raise_error(StandardError, "CoinGecko down")
      end
    end
  end
end
