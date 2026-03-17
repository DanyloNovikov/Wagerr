# frozen_string_literal: true

module Prices
  class Fetcher
    COINGECKO_IDS = {
      "STRK" => "starknet",
      "ETH"  => "ethereum",
      "USDC" => "usd-coin"
    }.freeze

    CACHE_KEY = "token_prices_usd"
    CACHE_TTL = 5.minutes

    def self.call
      Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL, race_condition_ttl: 10.seconds) { new.fetch }
    end

    def fetch
      ids = COINGECKO_IDS.values.join(",")
      data = ApiClients::Coingecko.new.fetch_prices(ids)

      COINGECKO_IDS.each_with_object({}) do |(symbol, gecko_id), prices|
        prices[symbol] = data.dig(gecko_id, "usd")
      end.compact
    rescue Faraday::Error => e
      Rails.logger.warn("[Prices::Fetcher] #{e.message}")
      {}
    end
  end
end
