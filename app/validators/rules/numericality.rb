# frozen_string_literal: true

module Rules
  class Numericality
    def initialize(field, greater_than: nil, less_than: nil, in: nil, message: nil)
      @field = field
      @gt = greater_than
      @lt = less_than
      @range = binding.local_variable_get(:in)
      @message = message
    end

    def call(params, errors)
      value = params[@field]
      return if value.blank? # Let Presence handle blank

      num = value.to_i

      if @gt && num <= @gt
        errors[@field] = @message || "#{@field.to_s.humanize} must be greater than #{@gt}"
      elsif @lt && num >= @lt
        errors[@field] = @message || "#{@field.to_s.humanize} must be less than #{@lt}"
      elsif @range && !@range.cover?(num)
        errors[@field] = @message || "#{@field.to_s.humanize} must be between #{@range.first} and #{@range.last}"
      end
    end
  end
end
