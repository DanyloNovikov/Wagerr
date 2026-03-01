# frozen_string_literal: true

module ApiClients
  class Base
    private

    def build_connection(base_url, headers = {})
      Faraday.new(url: base_url) do |f|
        f.request :json
        f.response :json
        f.headers.merge!(headers)
        f.options.timeout = 15
        f.options.open_timeout = 5
      end
    end
  end
end
