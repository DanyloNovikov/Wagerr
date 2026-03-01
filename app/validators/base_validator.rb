# frozen_string_literal: true

class BaseValidator
  class ValidationError < StandardError
    attr_reader :field_errors

    def initialize(field_errors)
      @field_errors = field_errors
      super(field_errors.values.first)
    end
  end

  attr_reader :errors

  def initialize
    @errors = {}
  end

  def validate!(params)
    @errors = {}
    rules.each { |rule| rule.call(params, @errors) }
    raise ValidationError, @errors if @errors.any?
    true
  end

  def valid?(params)
    @errors = {}
    rules.each { |rule| rule.call(params, @errors) }
    @errors.empty?
  end

  private

  def rules
    raise NotImplementedError, "#{self.class}#rules must return an array of callables"
  end
end
