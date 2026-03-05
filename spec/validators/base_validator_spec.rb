# frozen_string_literal: true

require "rails_helper"

RSpec.describe BaseValidator do
  # Concrete subclass wired up inline for each example group.
  def build_validator(*rules_array)
    Class.new(described_class) do
      define_method(:rules) { rules_array }
    end.new
  end

  describe "#validate!" do
    context "when all rules pass" do
      it "returns true" do
        v = build_validator
        expect(v.validate!({})).to be true
      end
    end

    context "when a rule adds an error" do
      it "raises ValidationError" do
        rule = ->(params, errors) { errors[:name] = "Name is required" }
        v = build_validator(rule)
        expect { v.validate!({}) }.to raise_error(BaseValidator::ValidationError)
      end

      it "populates field_errors on the exception" do
        rule = ->(params, errors) { errors[:name] = "Name is required" }
        v = build_validator(rule)
        begin
          v.validate!({})
        rescue BaseValidator::ValidationError => e
          expect(e.field_errors).to eq({ name: "Name is required" })
        end
      end

      it "sets the exception message to the first error value" do
        rule = ->(params, errors) { errors[:email] = "Email is invalid" }
        v = build_validator(rule)
        expect { v.validate!({}) }.to raise_error(BaseValidator::ValidationError, "Email is invalid")
      end
    end

    context "when multiple rules add errors" do
      it "collects all errors before raising" do
        rule1 = ->(params, errors) { errors[:a] = "A is bad" }
        rule2 = ->(params, errors) { errors[:b] = "B is bad" }
        v = build_validator(rule1, rule2)
        begin
          v.validate!({})
        rescue BaseValidator::ValidationError => e
          expect(e.field_errors.keys).to contain_exactly(:a, :b)
        end
      end
    end

    it "resets errors between successive calls" do
      called = 0
      rule = ->(params, errors) {
        called += 1
        errors[:x] = "fail" if called == 1
      }
      v = build_validator(rule)
      expect { v.validate!({}) }.to raise_error(BaseValidator::ValidationError)
      expect(v.validate!({})).to be true
    end
  end

  describe "#valid?" do
    it "returns true when no rules add errors" do
      v = build_validator
      expect(v.valid?({})).to be true
    end

    it "returns false when a rule adds an error" do
      rule = ->(params, errors) { errors[:x] = "bad" }
      v = build_validator(rule)
      expect(v.valid?({})).to be false
    end

    it "does not raise even when there are errors" do
      rule = ->(params, errors) { errors[:x] = "bad" }
      v = build_validator(rule)
      expect { v.valid?({}) }.not_to raise_error
    end

    it "populates #errors after a failing call" do
      rule = ->(params, errors) { errors[:field] = "broken" }
      v = build_validator(rule)
      v.valid?({})
      expect(v.errors).to eq({ field: "broken" })
    end

    it "clears #errors between calls" do
      called = 0
      rule = ->(params, errors) {
        called += 1
        errors[:x] = "fail" if called == 1
      }
      v = build_validator(rule)
      v.valid?({})
      expect(v.valid?({})).to be true
      expect(v.errors).to be_empty
    end
  end

  describe "subclass without #rules override" do
    it "raises NotImplementedError" do
      bare = Class.new(described_class).new
      expect { bare.validate!({}) }.to raise_error(NotImplementedError)
    end
  end

  describe BaseValidator::ValidationError do
    it "exposes field_errors" do
      err = described_class.new({ email: "is invalid" })
      expect(err.field_errors).to eq({ email: "is invalid" })
    end

    it "is a StandardError" do
      expect(described_class.ancestors).to include(StandardError)
    end
  end
end
