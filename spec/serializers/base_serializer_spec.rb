# frozen_string_literal: true

require "rails_helper"

RSpec.describe BaseSerializer do
  let(:concrete_class) do
    Class.new(described_class) do
      def as_json
        { id: @record[:id], name: @record[:name] }
      end
    end
  end

  describe "#as_json" do
    it "raises NotImplementedError on the abstract base class" do
      record = { id: 1 }
      expect { described_class.new(record).as_json }.to raise_error(NotImplementedError)
    end

    it "delegates to the subclass implementation" do
      result = concrete_class.new({ id: 42, name: "Test" }).as_json
      expect(result).to eq({ id: 42, name: "Test" })
    end
  end

  describe ".many" do
    it "returns an array of serialized hashes" do
      collection = [ { id: 1, name: "First" }, { id: 2, name: "Second" } ]
      result = concrete_class.many(collection)
      expect(result).to eq([
        { id: 1, name: "First" },
        { id: 2, name: "Second" }
      ])
    end

    it "returns an empty array for an empty collection" do
      expect(concrete_class.many([])).to eq([])
    end

    it "preserves order" do
      collection = (1..5).map { |n| { id: n, name: "Item #{n}" } }
      result = concrete_class.many(collection)
      expect(result.map { |h| h[:id] }).to eq([ 1, 2, 3, 4, 5 ])
    end

    it "works with a single-element collection" do
      result = concrete_class.many([ { id: 1, name: "Solo" } ])
      expect(result).to eq([ { id: 1, name: "Solo" } ])
    end
  end

  describe "#initialize" do
    it "stores the record for subclass access" do
      serializer = concrete_class.new({ id: 99, name: "Stored" })
      expect(serializer.as_json[:id]).to eq(99)
    end
  end
end
