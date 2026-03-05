# frozen_string_literal: true

module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user, :current_admin_user

    def connect
      self.current_user = find_jwt_user
      self.current_admin_user = find_admin_user

      reject_unauthorized_connection unless current_user || current_admin_user
    end

    private

    def find_jwt_user
      token = request.params[:token]
      return nil if token.blank?

      decoded = Auth::TokenDecoder.new(token: token).call
      User.find_by(id: decoded[:user_id])
    rescue JWT::DecodeError, JWT::ExpiredSignature
      nil
    end

    def find_admin_user
      env["warden"]&.user(:admin_user)
    end
  end
end
