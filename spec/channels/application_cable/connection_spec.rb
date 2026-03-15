# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  let(:user)      { create(:user) }
  let(:jwt_token) { jwt_token_for(user) }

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
      travel_to(25.hours.ago) { Auth::TokenIssuer.new(user: user).call }
    end

    it "rejects the connection" do
      expect { connect "/cable?token=#{expired_token}" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

  describe "when a JWT token references a deleted user" do
    let(:token_for_deleted_user) { Auth::TokenIssuer.new(user: user).call }

    before { user.destroy! }

    it "rejects the connection" do
      expect { connect "/cable?token=#{token_for_deleted_user}" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

  describe "when the token param is an empty string" do
    it "rejects the connection" do
      expect { connect "/cable?token=" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

  describe "when the token is malformed garbage" do
    it "rejects the connection" do
      expect { connect "/cable?token=aaaa.bbbb.not-base64-!!!" }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
    end
  end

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

    it "leaves current_user nil" do
      connect "/cable", env: { "warden" => warden_mock }
      expect(connection.current_user).to be_nil
    end
  end

  describe "when warden exists but returns nil for admin_user" do
    let(:warden_mock) { instance_double(Warden::Proxy) }

    before do
      allow(warden_mock).to receive(:user).with(:admin_user).and_return(nil)
    end

    it "rejects the connection" do
      expect { connect "/cable", env: { "warden" => warden_mock } }
        .to raise_error(ActionCable::Connection::Authorization::UnauthorizedError)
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
