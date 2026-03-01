# frozen_string_literal: true

require "rails_helper"

RSpec.describe Game, type: :model do
  describe "validations" do
    subject { build(:game) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_uniqueness_of(:name) }
    # slug is auto-generated from name via before_validation callback
    it { is_expected.to validate_uniqueness_of(:slug) }
    it { is_expected.to validate_numericality_of(:min_players).is_greater_than(0) }
    it { is_expected.to validate_numericality_of(:max_players).is_greater_than(0) }
  end

  describe "associations" do
    it { is_expected.to have_many(:matches) }
  end

  describe "slug format" do
    it "accepts valid slugs" do
      game = build(:game, slug: "clash-royale")
      expect(game).to be_valid
    end

    it "rejects invalid slugs" do
      game = build(:game, slug: "Clash Royale!")
      expect(game).not_to be_valid
    end
  end

  describe "auto slug generation" do
    it "generates slug from name on create" do
      game = create(:game, name: "Brawl Stars", slug: nil)
      expect(game.slug).to eq("brawl-stars")
    end
  end

  describe ".active" do
    it "returns only active games" do
      active = create(:game, active: true)
      create(:game, active: false)

      expect(described_class.active).to eq([ active ])
    end
  end
end
