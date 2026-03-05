# frozen_string_literal: true

module ApiClients
  class Base
    private

    def build_connection(base_url, headers = {})
      Faraday.new(url: base_url) do |f|
        f.request :json
        f.request :retry, {
          max: 3,
          interval: 0.5,
          interval_randomness: 0.5,
          backoff_factor: 2,
          retry_statuses: [ 429, 503 ],
          retry_block: ->(env, _opts, _retries, _exc) {
            retry_after = env&.response_headers&.[]("x-ratelimit-retry-after")
            if retry_after
              sleep_secs = retry_after.to_f / 1_000 # milliseconds → seconds
              sleep(sleep_secs) if sleep_secs.positive? && sleep_secs < 10
            end
          }
        }
        f.response :json
        f.headers.merge!(headers)
        f.options.timeout = 15
        f.options.open_timeout = 5
      end
    end
  end
end
