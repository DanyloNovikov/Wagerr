# frozen_string_literal: true

class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  rescue_from ::BaseValidator::ValidationError do |e|
    render json: { errors: e.field_errors }, status: :unprocessable_entity
  end

  rescue_from ActiveRecord::RecordNotFound do |_e|
    if request.format.json? || request.xhr?
      render json: { error: "Not found" }, status: :not_found
    else
      redirect_to root_path, alert: "Record not found"
    end
  end
end
