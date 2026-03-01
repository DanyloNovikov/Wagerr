# frozen_string_literal: true

module Rules
  class Length
    def initialize(field, min: nil, max: nil, message: nil)
      @field = field
      @min = min
      @max = max
      @message = message
    end

    def call(params, errors)
      value = params[@field].to_s
      return if value.blank? # Let Presence handle blank

      if @min && value.length < @min
        errors[@field] = @message || "#{@field.to_s.humanize} is too short (minimum #{@min} characters)"
      elsif @max && value.length > @max
        errors[@field] = @message || "#{@field.to_s.humanize} is too long (maximum #{@max} characters)"
      end
    end
  end
end
