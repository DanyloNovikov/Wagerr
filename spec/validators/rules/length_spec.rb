# frozen_string_literal: true

require "rails_helper"

RSpec.describe Rules::Length do
  def call_rule(field, params, **options)
    rule = described_class.new(field, **options)
    errors = {}
    rule.call(params, errors)
    errors
  end

  describe "#call" do
    context "when value is blank" do
      it "adds no error for nil (defers to Presence)" do
        expect(call_rule(:name, { name: nil }, min: 2)).to be_empty
      end

      it "adds no error for empty string (defers to Presence)" do
        expect(call_rule(:name, { name: "" }, min: 2)).to be_empty
      end
    end

    context "with min constraint" do
      it "passes when value length equals min" do
        expect(call_rule(:name, { name: "Ab" }, min: 2)).to be_empty
      end

      it "passes when value length exceeds min" do
        expect(call_rule(:name, { name: "Alice" }, min: 2)).to be_empty
      end

      it "fails when value is shorter than min" do
        errors = call_rule(:name, { name: "A" }, min: 2)
        expect(errors[:name]).to eq("Name is too short (minimum 2 characters)")
      end

      it "uses a custom message when provided" do
        errors = call_rule(:title, { title: "X" },
                           min: 2, message: "Title must be at least 2 chars")
        expect(errors[:title]).to eq("Title must be at least 2 chars")
      end
    end

    context "with max constraint" do
      it "passes when value length equals max" do
        expect(call_rule(:name, { name: "A" * 50 }, max: 50)).to be_empty
      end

      it "passes when value length is below max" do
        expect(call_rule(:name, { name: "Alice" }, max: 50)).to be_empty
      end

      it "fails when value exceeds max" do
        errors = call_rule(:name, { name: "A" * 51 }, max: 50)
        expect(errors[:name]).to eq("Name is too long (maximum 50 characters)")
      end

      it "uses a custom message when provided" do
        errors = call_rule(:bio, { bio: "A" * 201 },
                           max: 200, message: "Bio is way too long")
        expect(errors[:bio]).to eq("Bio is way too long")
      end
    end

    context "with both min and max constraints" do
      it "passes when value is within range" do
        expect(call_rule(:in_game_name, { in_game_name: "Player1" }, min: 2, max: 50)).to be_empty
      end

      it "fails for too short (min is checked first)" do
        errors = call_rule(:in_game_name, { in_game_name: "X" }, min: 2, max: 50)
        expect(errors[:in_game_name]).to include("too short")
      end

      it "fails for too long" do
        errors = call_rule(:in_game_name, { in_game_name: "X" * 51 }, min: 2, max: 50)
        expect(errors[:in_game_name]).to include("too long")
      end
    end

    it "converts the value to string before checking (handles non-string types)" do
      # Integer 12 → "12" → length 2, passes min: 2
      expect(call_rule(:code, { code: 12 }, min: 2)).to be_empty
    end

    it "does not modify existing errors in the hash" do
      errors = { other: "existing" }
      rule = described_class.new(:name, min: 2)
      rule.call({ name: "Alice" }, errors)
      expect(errors).to eq({ other: "existing" })
    end
  end
end
