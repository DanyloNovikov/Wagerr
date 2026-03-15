# frozen_string_literal: true

require "rails_helper"

RSpec.describe Provider, type: :model do
  describe "associations" do
    it { is_expected.to have_many(:games).dependent(:nullify) }
  end

  describe "validations" do
    subject { build(:provider) }

    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_uniqueness_of(:slug) }
    it { is_expected.to validate_presence_of(:provider_type) }
    it { is_expected.to validate_presence_of(:base_url) }

    it "is invalid when slug is blank after generation (name is blank)" do
      provider = build(:provider, name: nil, slug: nil)
      expect(provider).not_to be_valid
      expect(provider.errors[:slug]).to be_present
    end
  end

  describe "callbacks" do
    describe "#generate_slug" do
      context "when slug is not provided" do
        it "generates slug from name on create" do
          provider = create(:provider, name: "Chess Com", slug: nil)
          expect(provider.slug).to eq("chess-com")
        end
      end

      context "when slug is already set" do
        it "does not overwrite the existing slug" do
          provider = create(:provider, name: "Chess Com", slug: "custom-slug")
          expect(provider.slug).to eq("custom-slug")
        end
      end

      context "when name contains special characters" do
        it "parameterizes the name into a valid slug" do
          provider = create(:provider, name: "Clash Royale API!", slug: nil)
          expect(provider.slug).to eq("clash-royale-api")
        end
      end
    end
  end

  describe "scopes" do
    describe ".active" do
      let!(:active_provider) { create(:provider, active: true) }
      let!(:inactive_provider) { create(:provider, active: false) }

      it "includes active providers" do
        expect(Provider.active).to include(active_provider)
      end

      it "excludes inactive providers" do
        expect(Provider.active).not_to include(inactive_provider)
      end
    end
  end

  describe "factory" do
    it "creates a valid record" do
      expect(build(:provider)).to be_valid
    end

    it "creates a valid :chess_com record" do
      expect(build(:provider, :chess_com)).to be_valid
    end

    it "creates a valid :supercell record" do
      expect(build(:provider, :supercell)).to be_valid
    end
  end
end
