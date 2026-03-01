# frozen_string_literal: true

module ApiClients
  class Coingecko < Base
    BASE_URL = "https://api.coingecko.com"

    def fetch_prices(ids, vs_currency = "usd")
      response = connection.get("/api/v3/simple/price", {
        ids: ids,
        vs_currencies: vs_currency
      })

      return {} unless response.success?

      response.body
    end

    private

    def connection
      @connection ||= build_connection(BASE_URL)
    end
  end
end
