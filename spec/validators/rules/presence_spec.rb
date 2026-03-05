# frozen_string_literal: true

require "rails_helper"

RSpec.describe Rules::Presence do
  def call_rule(field, params, message: nil)
    rule = message ? described_class.new(field, message: message) : described_class.new(field)
    errors = {}
    rule.call(params, errors)
    errors
  end

  describe "#call" do
    context "when the field is present" do
      it "adds no error for a non-blank string" do
        expect(call_rule(:name, { name: "Alice" })).to be_empty
      end

      it "adds no error for an integer value" do
        expect(call_rule(:amount, { amount: 42 })).to be_empty
      end
    end

    context "when the field is blank" do
      it "adds a default error for nil" do
        errors = call_rule(:name, { name: nil })
        expect(errors[:name]).to eq("Name is required")
      end

      it "adds a default error for empty string" do
        errors = call_rule(:name, { name: "" })
        expect(errors[:name]).to eq("Name is required")
      end

      it "adds a default error for whitespace-only string" do
        errors = call_rule(:name, { name: "   " })
        expect(errors[:name]).to eq("Name is required")
      end

      it "adds a default error when key is missing from params" do
        errors = call_rule(:name, {})
        expect(errors[:name]).to eq("Name is required")
      end
    end

    context "with a custom message" do
      it "uses the provided message" do
        errors = call_rule(:game_slug, { game_slug: nil }, message: "Please select a game")
        expect(errors[:game_slug]).to eq("Please select a game")
      end
    end

    context "with a multi-word field name" do
      it "humanizes the field name in the default message" do
        errors = call_rule(:in_game_name, { in_game_name: nil })
        expect(errors[:in_game_name]).to eq("In game name is required")
      end
    end

    it "does not modify existing errors in the hash" do
      errors = { other_field: "existing error" }
      rule = described_class.new(:name)
      rule.call({ name: "filled" }, errors)
      expect(errors).to eq({ other_field: "existing error" })
    end
  end
end
