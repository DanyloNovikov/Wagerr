# frozen_string_literal: true

require "rails_helper"

RSpec.describe Prices::Fetcher do
  def build_faraday_stub(&block)
    stubs = Faraday::Adapter::Test::Stubs.new(&block)
    Faraday.new do |f|
      f.response :json
      f.adapter :test, stubs
    end
  end

  let(:gecko_success_body) do
    {
      "starknet" => { "usd" => 0.45 },
      "ethereum" => { "usd" => 3_100.12 },
      "usd-coin" => { "usd" => 1.00 }
    }
  end

  before { Rails.cache.clear }

  describe ".call (class method)" do
    context "cache miss — first call fetches from CoinGecko" do
      before do
        conn = build_faraday_stub do |stubs|
          stubs.get("/api/v3/simple/price") { [ 200, { "Content-Type" => "application/json" }, gecko_success_body ] }
        end
        allow_any_instance_of(ApiClients::Coingecko).to receive(:connection).and_return(conn)
      end

      it "returns a hash of symbol → USD price" do
        result = described_class.call

        expect(result).to eq("STRK" => 0.45, "ETH" => 3_100.12, "USDC" => 1.00)
      end

      it "includes STRK price" do
        expect(described_class.call["STRK"]).to eq(0.45)
      end

      it "includes ETH price" do
        expect(described_class.call["ETH"]).to eq(3_100.12)
      end

      it "includes USDC price" do
        expect(described_class.call["USDC"]).to eq(1.00)
      end
    end

    context "cache hit — second call does not fetch from CoinGecko" do
      let(:cached_prices) { { "STRK" => 0.40, "ETH" => 3_000.0, "USDC" => 1.00 } }

      before do
        allow(Rails.cache).to receive(:fetch)
          .with(Prices::Fetcher::CACHE_KEY, expires_in: Prices::Fetcher::CACHE_TTL, race_condition_ttl: 10.seconds)
          .and_return(cached_prices)
      end

      it "returns the cached prices without hitting the API" do
        expect(ApiClients::Coingecko).not_to receive(:new)

        result = described_class.call

        expect(result).to eq(cached_prices)
      end
    end

    context "cache — Rails.cache.fetch is called with the correct key and TTL" do
      before do
        conn = build_faraday_stub do |stubs|
          stubs.get("/api/v3/simple/price") { [ 200, {}, gecko_success_body ] }
        end
        allow_any_instance_of(ApiClients::Coingecko).to receive(:connection).and_return(conn)
      end

      it "calls Rails.cache.fetch with CACHE_KEY, CACHE_TTL and race_condition_ttl" do
        expect(Rails.cache).to receive(:fetch)
          .with(Prices::Fetcher::CACHE_KEY, expires_in: Prices::Fetcher::CACHE_TTL, race_condition_ttl: 10.seconds)
          .and_call_original

        described_class.call
      end
    end
  end

  describe "#fetch (instance method)" do
    context "when CoinGecko returns a successful response" do
      before do
        conn = build_faraday_stub do |stubs|
          stubs.get("/api/v3/simple/price") { [ 200, {}, gecko_success_body ] }
        end
        allow_any_instance_of(ApiClients::Coingecko).to receive(:connection).and_return(conn)
      end

      it "maps CoinGecko IDs back to token symbols" do
        result = described_class.new.fetch

        expect(result.keys).to match_array(%w[STRK ETH USDC])
      end

      it "omits tokens whose gecko_id is missing from the response" do
        partial_body = { "starknet" => { "usd" => 0.45 } }
        conn = build_faraday_stub do |stubs|
          stubs.get("/api/v3/simple/price") { [ 200, {}, partial_body ] }
        end
        allow_any_instance_of(ApiClients::Coingecko).to receive(:connection).and_return(conn)

        result = described_class.new.fetch

        expect(result.keys).to eq(%w[STRK])
        expect(result).not_to have_key("ETH")
        expect(result).not_to have_key("USDC")
      end
    end

    context "when CoinGecko returns a non-success status" do
      before do
        conn = build_faraday_stub do |stubs|
          stubs.get("/api/v3/simple/price") { [ 429, {}, {} ] }
        end
        allow_any_instance_of(ApiClients::Coingecko).to receive(:connection).and_return(conn)
      end

      it "returns an empty hash (non-success responses return {})" do
        result = described_class.new.fetch

        expect(result).to eq({})
      end
    end

    context "when a Faraday network error occurs" do
      before do
        allow_any_instance_of(ApiClients::Coingecko).to receive(:fetch_prices)
          .and_raise(Faraday::ConnectionFailed.new("connection refused"))
      end

      it "rescues the error and returns an empty hash" do
        result = described_class.new.fetch

        expect(result).to eq({})
      end

      it "does not propagate the exception" do
        expect { described_class.new.fetch }.not_to raise_error
      end
    end

    context "when a Faraday timeout occurs" do
      before do
        allow_any_instance_of(ApiClients::Coingecko).to receive(:fetch_prices)
          .and_raise(Faraday::TimeoutError.new("timeout"))
      end

      it "returns an empty hash" do
        expect(described_class.new.fetch).to eq({})
      end
    end
  end

  describe "constants" do
    it "maps STRK to the starknet CoinGecko ID" do
      expect(described_class::COINGECKO_IDS["STRK"]).to eq("starknet")
    end

    it "maps ETH to the ethereum CoinGecko ID" do
      expect(described_class::COINGECKO_IDS["ETH"]).to eq("ethereum")
    end

    it "maps USDC to the usd-coin CoinGecko ID" do
      expect(described_class::COINGECKO_IDS["USDC"]).to eq("usd-coin")
    end

    it "sets CACHE_TTL to 5 minutes" do
      expect(described_class::CACHE_TTL).to eq(5.minutes)
    end

    it "sets CACHE_KEY to 'token_prices_usd'" do
      expect(described_class::CACHE_KEY).to eq("token_prices_usd")
    end
  end

  describe "logging on error" do
    before do
      allow_any_instance_of(ApiClients::Coingecko).to receive(:fetch_prices) # rubocop:disable RSpec/AnyInstance
        .and_raise(Faraday::ConnectionFailed.new("connection refused"))
    end

    it "logs a warning with the error message" do
      expect(Rails.logger).to receive(:warn).with(/Prices::Fetcher.*connection refused/)
      described_class.new.fetch
    end
  end

  describe "CoinGecko returns empty body" do
    before do
      conn = build_faraday_stub do |stubs|
        stubs.get("/api/v3/simple/price") { [200, {}, {}] }
      end
      allow_any_instance_of(ApiClients::Coingecko).to receive(:connection).and_return(conn) # rubocop:disable RSpec/AnyInstance
    end

    it "returns an empty hash" do
      expect(described_class.new.fetch).to eq({})
    end
  end
end
