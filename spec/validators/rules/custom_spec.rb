# frozen_string_literal: true

require "rails_helper"

RSpec.describe Rules::Custom do
  describe "#call" do
    it "delegates to the block with params and errors" do
      received_params = nil
      received_errors = nil
      rule = described_class.new { |p, e| received_params = p; received_errors = e }

      params = { user: "Alice" }
      errors = {}
      rule.call(params, errors)

      expect(received_params).to eq(params)
      expect(received_errors).to eq(errors)
    end

    it "allows the block to add errors" do
      rule = described_class.new { |_p, e| e[:general] = "Something went wrong" }
      errors = {}
      rule.call({}, errors)
      expect(errors[:general]).to eq("Something went wrong")
    end

    it "does not add errors when block does not set any" do
      rule = described_class.new { |_p, _e| nil }
      errors = {}
      rule.call({}, errors)
      expect(errors).to be_empty
    end

    it "accepts an optional field positional argument (unused by the rule itself)" do
      rule = described_class.new(:email) { |_p, e| e[:email] = "invalid" }
      errors = {}
      rule.call({}, errors)
      expect(errors[:email]).to eq("invalid")
    end

    it "can read params inside the block" do
      rule = described_class.new { |p, e| e[:banned] = "User is banned" if p[:banned] }
      errors = {}
      rule.call({ banned: true }, errors)
      expect(errors[:banned]).to eq("User is banned")
    end

    it "does not add errors when the condition is not met" do
      rule = described_class.new { |p, e| e[:banned] = "User is banned" if p[:banned] }
      errors = {}
      rule.call({ banned: false }, errors)
      expect(errors).to be_empty
    end

    it "raises NoMethodError when no block is given" do
      rule = described_class.new
      expect { rule.call({}, {}) }.to raise_error(NoMethodError)
    end
  end
end
