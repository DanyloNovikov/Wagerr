# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user)      { create(:user) }
  let(:jwt_token) { Auth::TokenIssuer.new(user: user).call }

  # ---------------------------------------------------------------------------
  # JWT user authentication
  # ---------------------------------------------------------------------------
  describe "when a valid JWT token is provided" do
    it "connects and identifies current_user" do
      connect "/cable?token=#{jwt_token}"
      expect(connection.current_user).to eq(user)
    end

    it "does not reject the connection" do
      expect { connect "/cable?token=#{jwt_token}" }.not_to raise_error
    end
  end

  describe "when no credentials are provided" do
    it "rejects the connection" do
      expect { connect "/cable" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

  describe "when an invalid JWT token is provided" do
    it "rejects the connection" do
      expect { connect "/cable?token=not.a.valid.token" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

  describe "when an expired JWT token is provided" do
    let(:expired_token) do
      # Travel far enough into the past that the 24h expiry has passed
      travel_to(25.hours.ago) { Auth::TokenIssuer.new(user: user).call }
    end

    it "rejects the connection" do
      expect { connect "/cable?token=#{expired_token}" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

  # ---------------------------------------------------------------------------
  # Warden admin user authentication
  # ---------------------------------------------------------------------------
  describe "when a valid admin_user warden session exists" do
    let(:admin_user) { create(:admin_user) }
    let(:warden_mock) { instance_double(Warden::Proxy) }

    before do
      allow(warden_mock).to receive(:user).with(:admin_user).and_return(admin_user)
    end

    it "connects and identifies current_admin_user" do
      connect "/cable", env: { "warden" => warden_mock }
      expect(connection.current_admin_user).to eq(admin_user)
    end
  end

  describe "when both a JWT user token and admin session are present" do
    let(:admin_user) { create(:admin_user) }
    let(:warden_mock) { instance_double(Warden::Proxy) }

    before do
      allow(warden_mock).to receive(:user).with(:admin_user).and_return(admin_user)
    end

    it "identifies both current_user and current_admin_user" do
      connect "/cable?token=#{jwt_token}", env: { "warden" => warden_mock }
      expect(connection.current_user).to eq(user)
      expect(connection.current_admin_user).to eq(admin_user)
    end
  end
end
