# frozen_string_literal: true

module Rules
  class Custom
    def initialize(field = nil, &block)
      @field = field
      @block = block
    end

    def call(params, errors)
      @block.call(params, errors)
    end
  end
end
