# frozen_string_literal: true

module Rules
  class Presence
    def initialize(field, message: nil)
      @field = field
      @message = message || "#{field.to_s.humanize} is required"
    end

    def call(params, errors)
      value = params[@field]
      errors[@field] = @message if value.blank?
    end
  end
end
