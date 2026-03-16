# frozen_string_literal: true

require "rails_helper"

RSpec.describe FeatureFlag, type: :model do
  describe "validations" do
    subject { build(:feature_flag) }

    it { should validate_presence_of(:key) }
    it { should validate_uniqueness_of(:key) }
  end

  describe "constants" do
    it "defines MATCH as 'match'" do
      expect(described_class::MATCH).to eq("match")
    end

    it "defines TOURNAMENT as 'tournament'" do
      expect(described_class::TOURNAMENT).to eq("tournament")
    end
  end

  describe "defaults" do
    it "defaults enabled to true" do
      flag = described_class.create!(key: "new_feature")
      expect(flag.enabled).to be true
    end
  end

  describe "description" do
    it "is optional" do
      flag = build(:feature_flag, description: nil)
      expect(flag).to be_valid
    end

    it "persists a description when provided" do
      flag = create(:feature_flag, description: "Controls X feature")
      expect(flag.reload.description).to eq("Controls X feature")
    end
  end

  describe ".enabled?" do
    context "when no flag record exists for the key" do
      it "returns true (default allow)" do
        expect(described_class.enabled?("nonexistent_key")).to be true
      end
    end

    context "when the flag record exists and is enabled" do
      let!(:flag) { create(:feature_flag, :match) }

      it "returns true" do
        expect(described_class.enabled?(FeatureFlag::MATCH)).to be true
      end
    end

    context "when the flag record exists and is disabled" do
      let!(:flag) { create(:feature_flag, :match, :disabled) }

      it "returns false" do
        expect(described_class.enabled?(FeatureFlag::MATCH)).to be false
      end
    end
  end

  describe ".disabled?" do
    context "when no flag record exists for the key" do
      it "returns false (default allow)" do
        expect(described_class.disabled?("nonexistent_key")).to be false
      end
    end

    context "when the flag record exists and is enabled" do
      let!(:flag) { create(:feature_flag, :match) }

      it "returns false" do
        expect(described_class.disabled?(FeatureFlag::MATCH)).to be false
      end
    end

    context "when the flag record exists and is disabled" do
      let!(:flag) { create(:feature_flag, :match, :disabled) }

      it "returns true" do
        expect(described_class.disabled?(FeatureFlag::MATCH)).to be true
      end
    end

    it "is the exact inverse of .enabled?" do
      create(:feature_flag, :match, :disabled)
      expect(described_class.disabled?(FeatureFlag::MATCH))
        .to eq(!described_class.enabled?(FeatureFlag::MATCH))
    end
  end

  describe "cache busting (after_commit)" do
    let(:cache_key) { "feature_flag/#{FeatureFlag::MATCH}" }

    before { Rails.cache.clear }

    context "when a flag is updated" do
      it "busts the cache so subsequent .enabled? reflects the new value" do
        flag = create(:feature_flag, :match)

        # Stub fetch to simulate a warm cache returning the old (enabled) value
        allow(Rails.cache).to receive(:fetch)
          .with(cache_key, expires_in: FeatureFlag::CACHE_TTL)
          .and_return(true)

        expect(described_class.enabled?(FeatureFlag::MATCH)).to be true

        # After update the stub must be cleared so the real fetch runs the block
        allow(Rails.cache).to receive(:fetch)
          .with(cache_key, expires_in: FeatureFlag::CACHE_TTL)
          .and_call_original

        flag.update!(enabled: false)

        expect(described_class.enabled?(FeatureFlag::MATCH)).to be false
      end

      it "calls Rails.cache.delete with the flag's cache key on update" do
        flag = create(:feature_flag, :match)

        expect(Rails.cache).to receive(:delete).with(cache_key)

        flag.update!(enabled: false)
      end
    end

    context "when a flag is created" do
      it "busts the cache so .enabled? returns the persisted value rather than the default" do
        # Simulate a warm cache that holds the default-allow (true) value
        allow(Rails.cache).to receive(:fetch)
          .with("feature_flag/new_key", expires_in: FeatureFlag::CACHE_TTL)
          .and_return(true)

        expect(described_class.enabled?("new_key")).to be true

        # After creation the stub is cleared; fetch now hits the DB
        allow(Rails.cache).to receive(:fetch)
          .with("feature_flag/new_key", expires_in: FeatureFlag::CACHE_TTL)
          .and_call_original

        create(:feature_flag, key: "new_key", enabled: false)

        expect(described_class.enabled?("new_key")).to be false
      end

      it "calls Rails.cache.delete with the flag's cache key on create" do
        expect(Rails.cache).to receive(:delete).with("feature_flag/new_key")

        create(:feature_flag, key: "new_key")
      end
    end
  end
end
