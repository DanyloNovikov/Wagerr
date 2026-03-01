# frozen_string_literal: true

class PricesController < ApplicationController
  def index
    prices = Prices::Fetcher.call

    render json: prices
  end
end
