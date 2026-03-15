# frozen_string_literal: true

module JwtAuthenticatable
  extend ActiveSupport::Concern

  private

  def authenticate_user_from_token!
    token = request.headers["Authorization"]&.split(" ")&.last
    return render json: { error: "Unauthorized" }, status: :unauthorized unless token

    decoded = Auth::TokenDecoder.new(token: token).call
    @current_jwt_user = User.find(decoded[:user_id])
  rescue JWT::DecodeError, JWT::ExpiredSignature, ActiveRecord::RecordNotFound
    render json: { error: "Unauthorized" }, status: :unauthorized
  end

  def current_jwt_user
    @current_jwt_user
  end

  def current_jwt_user_if_present
    return @current_jwt_user if @current_jwt_user

    token = request.headers["Authorization"]&.split(" ")&.last
    token ||= cookies.encrypted[:jwt]
    return nil unless token

    decoded = Auth::TokenDecoder.new(token: token).call
    User.find_by(id: decoded[:user_id])
  rescue JWT::DecodeError, JWT::ExpiredSignature
    nil
  end
end
