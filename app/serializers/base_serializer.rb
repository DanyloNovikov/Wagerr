# frozen_string_literal: true

class BaseSerializer
  def initialize(record)
    @record = record
  end

  def as_json
    raise NotImplementedError
  end

  def self.many(collection)
    collection.map { |record| new(record).as_json }
  end
end
