# frozen_string_literal: true

require "rails_helper"

RSpec.describe Rules::Numericality do
  def call_rule(field, params, **options)
    rule = described_class.new(field, **options)
    errors = {}
    rule.call(params, errors)
    errors
  end

  describe "#call" do
    context "when value is blank" do
      it "adds no error (defers to Presence rule)" do
        expect(call_rule(:amount, { amount: nil }, greater_than: 0)).to be_empty
      end

      it "adds no error for empty string" do
        expect(call_rule(:amount, { amount: "" }, greater_than: 0)).to be_empty
      end
    end

    context "with greater_than constraint" do
      it "passes when value is strictly greater" do
        expect(call_rule(:amount, { amount: "5" }, greater_than: 0)).to be_empty
      end

      it "fails when value equals the threshold" do
        errors = call_rule(:amount, { amount: "0" }, greater_than: 0)
        expect(errors[:amount]).to eq("Amount must be greater than 0")
      end

      it "fails when value is below the threshold" do
        errors = call_rule(:amount, { amount: "-1" }, greater_than: 0)
        expect(errors[:amount]).to eq("Amount must be greater than 0")
      end

      it "uses a custom message when provided" do
        errors = call_rule(:wager_amount, { wager_amount: "0" },
                           greater_than: 0, message: "Wager must be greater than zero")
        expect(errors[:wager_amount]).to eq("Wager must be greater than zero")
      end
    end

    context "with less_than constraint" do
      it "passes when value is strictly less" do
        expect(call_rule(:rate, { rate: "50" }, less_than: 100)).to be_empty
      end

      it "fails when value equals the threshold" do
        errors = call_rule(:rate, { rate: "100" }, less_than: 100)
        expect(errors[:rate]).to eq("Rate must be less than 100")
      end

      it "fails when value exceeds the threshold" do
        errors = call_rule(:rate, { rate: "101" }, less_than: 100)
        expect(errors[:rate]).to eq("Rate must be less than 100")
      end
    end

    context "with in (range) constraint" do
      it "passes when value is within the range" do
        expect(call_rule(:age, { age: "25" }, in: (18..65))).to be_empty
      end

      it "passes at range boundaries" do
        expect(call_rule(:age, { age: "18" }, in: (18..65))).to be_empty
        expect(call_rule(:age, { age: "65" }, in: (18..65))).to be_empty
      end

      it "fails when value is below range" do
        errors = call_rule(:age, { age: "17" }, in: (18..65))
        expect(errors[:age]).to eq("Age must be between 18 and 65")
      end

      it "fails when value is above range" do
        errors = call_rule(:age, { age: "66" }, in: (18..65))
        expect(errors[:age]).to eq("Age must be between 18 and 65")
      end

      it "uses a custom message when provided" do
        errors = call_rule(:players, { players: "3" },
                           in: (4..32), message: "Must be between 4 and 32")
        expect(errors[:players]).to eq("Must be between 4 and 32")
      end
    end

    context "with integer string conversion" do
      it "coerces a numeric string correctly" do
        expect(call_rule(:amount, { amount: "10" }, greater_than: 0)).to be_empty
      end

      it "coerces a non-numeric string to 0 (to_i behavior)" do
        errors = call_rule(:amount, { amount: "abc" }, greater_than: 0)
        expect(errors[:amount]).to eq("Amount must be greater than 0")
      end
    end

    it "does not modify existing errors in the hash" do
      errors = { other: "existing" }
      rule = described_class.new(:amount, greater_than: 0)
      rule.call({ amount: 5 }, errors)
      expect(errors).to eq({ other: "existing" })
    end
  end
end
