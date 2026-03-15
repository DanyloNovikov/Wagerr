# frozen_string_literal: true

require "rails_helper"

RSpec.describe Game, type: :model do
  describe "validations" do
    subject { build(:game) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_uniqueness_of(:name) }
    it { is_expected.to validate_uniqueness_of(:slug) }
    it { is_expected.to validate_numericality_of(:min_players).is_greater_than(0) }
    it { is_expected.to validate_numericality_of(:max_players).is_greater_than(0) }
  end

  describe "associations" do
    it { is_expected.to have_many(:matches).dependent(:restrict_with_error) }
    it { is_expected.to belong_to(:provider).optional }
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

    it "accepts a slug with only numbers" do
      game = build(:game, slug: "123")
      expect(game).to be_valid
    end

    it "rejects uppercase letters in slug" do
      game = build(:game, slug: "Chess")
      expect(game).not_to be_valid
    end

    it "rejects blank slug" do
      game = build(:game, slug: "")
      expect(game).not_to be_valid
    end

    it "includes custom format error message" do
      game = build(:game, slug: "BAD SLUG!")
      game.valid?
      expect(game.errors[:slug]).to include("must contain only lowercase letters, numbers, and hyphens")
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

  describe "min_not_greater_than_max custom validation" do
    it "is valid when min_players equals max_players" do
      game = build(:game, min_players: 2, max_players: 2)

      expect(game).to be_valid
    end

    it "is valid when min_players is less than max_players" do
      game = build(:game, min_players: 1, max_players: 2)

      expect(game).to be_valid
    end

    it "is invalid when min_players is greater than max_players" do
      game = build(:game, min_players: 3, max_players: 2)

      expect(game).not_to be_valid
      expect(game.errors[:min_players]).to include("cannot be greater than max_players")
    end
  end

  describe "#to_param" do
    it "returns the slug" do
      game = build(:game, slug: "chess-com")

      expect(game.to_param).to eq("chess-com")
    end
  end

  describe "slug auto-generation" do
    it "generates slug from name on create when slug is blank" do
      game = create(:game, name: "Clash Royale", slug: nil)

      expect(game.slug).to eq("clash-royale")
    end

    it "does not overwrite an explicitly set slug" do
      game = create(:game, name: "Chess", slug: "my-chess-slug")

      expect(game.slug).to eq("my-chess-slug")
    end

    it "does not regenerate slug on update" do
      game = create(:game, name: "Brawl Stars")
      original_slug = game.slug
      game.update!(name: "Brawl Stars Updated")

      expect(game.slug).to eq(original_slug)
    end
  end

  describe "defaults" do
    it "defaults active to true" do
      game = described_class.new
      expect(game.active).to be true
    end

    it "defaults position to 0" do
      game = described_class.new
      expect(game.position).to eq(0)
    end

    it "defaults min_players and max_players to 2" do
      game = described_class.new
      expect(game.min_players).to eq(2)
      expect(game.max_players).to eq(2)
    end
  end
end
