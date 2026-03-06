# frozen_string_literal: true

class AdminController < ApplicationController
  before_action :authenticate_admin_user!

  private

  def authenticate_admin_user!
    redirect_to new_admin_user_session_path unless current_admin_user
  end

  def current_admin_user
    @current_admin_user ||= warden.authenticate(scope: :admin_user)
  end
  helper_method :current_admin_user
end
