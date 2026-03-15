# frozen_string_literal: true

require "rails_helper"


RSpec.describe ApiClients::Supercell do

  def test_client(api_url: "https://api.clashroyale.com/v1", api_key: "test-key", &stubs_block)
    stubs = Faraday::Adapter::Test::Stubs.new(&stubs_block)

    conn = Faraday.new(url: api_url) do |f|
      f.response :json
      f.adapter :test, stubs
    end

    client = described_class.new(api_url, api_key)
    allow(client).to receive(:connection).and_return(conn)
    client
  end


  describe ".normalize_tag" do
    it "upcases a lowercase tag without a hash prefix" do
      expect(described_class.normalize_tag("abc123")).to eq("#ABC123")
    end

    it "prepends # when the tag has no hash prefix and is already uppercase" do
      expect(described_class.normalize_tag("ABC123")).to eq("#ABC123")
    end

    it "does not double-prepend # when the tag already starts with #" do
      expect(described_class.normalize_tag("#ABC123")).to eq("#ABC123")
    end

    it "strips leading and trailing whitespace before normalizing" do
      expect(described_class.normalize_tag("  abc123  ")).to eq("#ABC123")
    end

    it "upcases a lowercase tag that already has a hash prefix" do
      expect(described_class.normalize_tag("#abc123")).to eq("#ABC123")
    end

    it "leaves a tag in canonical form unchanged" do
      expect(described_class.normalize_tag("#ABCDEF")).to eq("#ABCDEF")
    end

    it "strips whitespace around a hash-prefixed lowercase tag" do
      expect(described_class.normalize_tag("  #abc  ")).to eq("#ABC")
    end

    it "handles an empty string" do
      expect(described_class.normalize_tag("")).to eq("#")
    end

    it "handles nil by returning just a hash" do
      expect(described_class.normalize_tag(nil)).to eq("#")
    end
  end


  describe "#healthy?" do
    context "when the API responds with 200 and rate limit headers" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/locations") do
            [
              200,
              {
                "x-ratelimit-limit" => "100",
                "x-ratelimit-remaining" => "95"
              },
              {}
            ]
          end
        end
      end

      it "returns ok: true" do
        expect(client.healthy?[:ok]).to be(true)
      end

      it "captures the rate_limit header" do
        expect(client.healthy?[:rate_limit]).to eq("100")
      end

      it "captures the rate_remaining header" do
        expect(client.healthy?[:rate_remaining]).to eq("95")
      end

      it "includes the HTTP status" do
        expect(client.healthy?[:status]).to eq(200)
      end
    end

    context "when the API responds with 403 Forbidden" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/locations") { [ 403, {}, { "reason" => "accessDenied" } ] }
        end
      end

      it "returns ok: false" do
        expect(client.healthy?[:ok]).to be(false)
      end

      it "includes status 403" do
        expect(client.healthy?[:status]).to eq(403)
      end
    end

    context "when a Faraday network error is raised" do
      let(:client) do
        c = described_class.new("https://api.clashroyale.com/v1", "key")
        conn = instance_double(Faraday::Connection)
        allow(conn).to receive(:get).and_raise(Faraday::ConnectionFailed.new("connection refused"))
        allow(c).to receive(:connection).and_return(conn)
        c
      end

      it "returns ok: false" do
        expect(client.healthy?[:ok]).to be(false)
      end

      it "returns nil status" do
        expect(client.healthy?[:status]).to be_nil
      end

      it "includes the error message" do
        expect(client.healthy?[:error]).to include("connection refused")
      end
    end
  end


  describe "#player_exists?" do
    context "when the player exists (200)" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 200, {}, { "tag" => "#ABC123", "name" => "TestPlayer" } ] }
        end
      end

      it "returns true" do
        expect(client.player_exists?("#ABC123")).to be(true)
      end
    end

    context "when the player does not exist (404)" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23NOTFOUND") { [ 404, {}, { "reason" => "notFound" } ] }
        end
      end

      it "returns false" do
        expect(client.player_exists?("#NOTFOUND")).to be(false)
      end
    end

    context "when the API responds with 429 Too Many Requests" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 429, {}, { "reason" => "rateLimitExceeded" } ] }
        end
      end

      it "raises Faraday::TooManyRequestsError" do
        expect { client.player_exists?("#ABC123") }.to raise_error(Faraday::TooManyRequestsError)
      end
    end

    context "when the player tag causes a URI::InvalidURIError" do
      let(:client) do
        c = described_class.new("https://api.clashroyale.com/v1", "key")
        conn = instance_double(Faraday::Connection)
        allow(conn).to receive(:get).and_raise(URI::InvalidURIError)
        allow(c).to receive(:connection).and_return(conn)
        c
      end

      it "returns false instead of raising" do
        expect(client.player_exists?("#BAD TAG")).to be(false)
      end
    end

    context "when the API responds with 500" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 500, {}, {} ] }
        end
      end

      it "returns false" do
        expect(client.player_exists?("#ABC123")).to be(false)
      end
    end
  end


  describe "#fetch_profile" do
    let(:profile_body) do
      {
        "tag" => "#ABC123",
        "name" => "TestPlayer",
        "trophies" => 5000,
        "bestTrophies" => 6000,
        "expLevel" => 14,
        "wins" => 300,
        "losses" => 100,
        "battleCount" => 400,
        "clan" => { "name" => "TestClan" },
        "arena" => { "name" => "Arena 13" }
      }
    end

    context "when the API responds with 200" do
      let(:client) do
        body = profile_body
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 200, {}, body ] }
        end
      end

      it "returns a hash with the player name" do
        expect(client.fetch_profile("#ABC123")[:name]).to eq("TestPlayer")
      end

      it "returns the player tag" do
        expect(client.fetch_profile("#ABC123")[:tag]).to eq("#ABC123")
      end

      it "returns trophies" do
        expect(client.fetch_profile("#ABC123")[:trophies]).to eq(5000)
      end

      it "maps bestTrophies to best_trophies" do
        expect(client.fetch_profile("#ABC123")[:best_trophies]).to eq(6000)
      end

      it "returns exp_level" do
        expect(client.fetch_profile("#ABC123")[:exp_level]).to eq(14)
      end

      it "extracts clan_name from nested clan.name" do
        expect(client.fetch_profile("#ABC123")[:clan_name]).to eq("TestClan")
      end

      it "extracts arena from nested arena.name" do
        expect(client.fetch_profile("#ABC123")[:arena]).to eq("Arena 13")
      end

      it "includes wins, losses, and battle_count" do
        profile = client.fetch_profile("#ABC123")
        expect(profile[:wins]).to eq(300)
        expect(profile[:losses]).to eq(100)
        expect(profile[:battle_count]).to eq(400)
      end

      it "excludes nil fields via compact" do
        profile = client.fetch_profile("#ABC123")
        expect(profile).not_to have_key(:solo_victories)
        expect(profile).not_to have_key(:duo_victories)
      end
    end

    context "when the profile uses club instead of clan (Brawl Stars)" do
      let(:client) do
        body = profile_body.reject { |k, _| k == "clan" }.merge("club" => { "name" => "BrawlClub" })
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 200, {}, body ] }
        end
      end

      it "falls back to club.name for clan_name" do
        expect(client.fetch_profile("#ABC123")[:clan_name]).to eq("BrawlClub")
      end
    end

    context "when the API responds with 500 Internal Server Error" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 500, {}, { "reason" => "internalError" } ] }
        end
      end

      it "returns nil" do
        expect(client.fetch_profile("#ABC123")).to be_nil
      end
    end

    context "when the profile body has highestTrophies instead of bestTrophies" do
      let(:client) do
        body = profile_body.reject { |k, _| k == "bestTrophies" }.merge("highestTrophies" => 7000)
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 200, {}, body ] }
        end
      end

      it "falls back to highestTrophies for best_trophies" do
        expect(client.fetch_profile("#ABC123")[:best_trophies]).to eq(7000)
      end
    end

    context "when the API responds with 429" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123") { [ 429, {}, { "reason" => "rateLimitExceeded" } ] }
        end
      end

      it "raises Faraday::TooManyRequestsError" do
        expect { client.fetch_profile("#ABC123") }.to raise_error(Faraday::TooManyRequestsError)
      end
    end

    context "when the API responds with 404" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23MISSING") { [ 404, {}, { "reason" => "notFound" } ] }
        end
      end

      it "returns nil" do
        expect(client.fetch_profile("#MISSING")).to be_nil
      end
    end

    context "when the player tag causes a URI::InvalidURIError" do
      let(:client) do
        c = described_class.new("https://api.clashroyale.com/v1", "key")
        conn = instance_double(Faraday::Connection)
        allow(conn).to receive(:get).and_raise(URI::InvalidURIError)
        allow(c).to receive(:connection).and_return(conn)
        c
      end

      it "returns nil instead of raising" do
        expect(client.fetch_profile("#BAD TAG")).to be_nil
      end
    end
  end


  describe "#fetch_battlelog" do
    let(:battles) do
      [
        { "battleTime" => "20240115T143022.000Z", "type" => "PvP" },
        { "battleTime" => "20240115T120000.000Z", "type" => "PvP" }
      ]
    end

    context "when the API responds with 200 and returns a top-level array" do
      let(:client) do
        body = battles
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 200, {}, body ] }
        end
      end

      it "returns the array directly" do
        expect(client.fetch_battlelog("#ABC123")).to be_an(Array)
      end

      it "returns all battle entries" do
        expect(client.fetch_battlelog("#ABC123").length).to eq(2)
      end
    end

    context "when the API responds with 200 and wraps battles in an items key" do
      let(:client) do
        body = battles
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 200, {}, { "items" => body } ] }
        end
      end

      it "extracts the items array" do
        expect(client.fetch_battlelog("#ABC123")).to eq(battles)
      end
    end

    context "when the API responds with 429" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 429, {}, { "reason" => "rateLimitExceeded" } ] }
        end
      end

      it "raises Faraday::TooManyRequestsError" do
        expect { client.fetch_battlelog("#ABC123") }.to raise_error(Faraday::TooManyRequestsError)
      end
    end

    context "when the API responds with 503 Service Unavailable" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 503, {}, { "reason" => "serviceUnavailable" } ] }
        end
      end

      it "raises ApiClients::Supercell::ApiError" do
        expect { client.fetch_battlelog("#ABC123") }.to raise_error(ApiClients::Supercell::ApiError, /503/)
      end
    end

    context "when the API responds with 403 Forbidden" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 403, {}, { "reason" => "accessDenied" } ] }
        end
      end

      it "raises ApiClients::Supercell::ApiError" do
        expect { client.fetch_battlelog("#ABC123") }.to raise_error(ApiClients::Supercell::ApiError)
      end
    end

    context "when the API returns an empty array" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 200, {}, [] ] }
        end
      end

      it "returns an empty array" do
        expect(client.fetch_battlelog("#ABC123")).to eq([])
      end
    end

    context "when the body is a hash without items key" do
      let(:client) do
        test_client do |stubs|
          stubs.get("/v1/players/%23ABC123/battlelog") { [ 200, {}, { "paging" => {} } ] }
        end
      end

      it "returns the hash as-is" do
        expect(client.fetch_battlelog("#ABC123")).to eq({ "paging" => {} })
      end
    end
  end

  describe "#healthy?" do
    context "when a Faraday::TimeoutError is raised" do
      let(:client) do
        c = described_class.new("https://api.clashroyale.com/v1", "key")
        conn = instance_double(Faraday::Connection)
        allow(conn).to receive(:get).and_raise(Faraday::TimeoutError.new("read timeout"))
        allow(c).to receive(:connection).and_return(conn)
        c
      end

      it "returns ok: false with the timeout error message" do
        result = client.healthy?
        expect(result[:ok]).to be(false)
        expect(result[:error]).to include("timeout")
      end
    end
  end
end
