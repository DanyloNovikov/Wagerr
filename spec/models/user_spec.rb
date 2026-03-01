# frozen_string_literal: true

require "rails_helper"

RSpec.describe User, type: :model do
  describe "validations" do
    subject { build(:user) }

    it { is_expected.to validate_presence_of(:starknet_address) }

    # uniqueness matcher sets address to a value that fails format validation
    it "validates uniqueness of starknet_address" do
      create(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      user = build(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      expect(user).not_to be_valid
      expect(user.errors[:starknet_address]).to include("has already been taken")
    end

    # nonce is auto-generated via before_validation callback
    it { is_expected.to validate_length_of(:nickname).is_at_least(2).is_at_most(30).allow_blank }
    it { is_expected.to validate_numericality_of(:trust_score).is_greater_than_or_equal_to(0).is_less_than_or_equal_to(100) }
  end

  describe "associations" do
    it { is_expected.to have_many(:match_players).dependent(:destroy) }
    it { is_expected.to have_many(:matches).through(:match_players) }
  end

  describe "starknet address format" do
    it "accepts valid starknet addresses" do
      user = build(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      expect(user).to be_valid
    end

    it "rejects invalid addresses" do
      user = build(:user, starknet_address: "not_an_address")
      expect(user).not_to be_valid
    end

    it "downcases address before save" do
      user = create(:user, starknet_address: "0x049D36570D4E46F48E99674BD3FCC84644DDD6B96F7C741B1562B82F9E004DC7")
      expect(user.starknet_address).to eq("0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
    end
  end

  describe "#display_name" do
    it "returns nickname when present" do
      user = build(:user, nickname: "CryptoGamer")
      expect(user.display_name).to eq("CryptoGamer")
    end

    it "returns abbreviated address when no nickname" do
      user = build(:user, nickname: nil, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      expect(user.display_name).to eq("0x049d...4dc7")
    end
  end

  describe "#can_create_match?" do
    it "returns true for active user with high trust" do
      user = build(:user, banned: false, trust_score: 100)
      expect(user.can_create_match?).to be true
    end

    it "returns false for banned user" do
      user = build(:user, :banned)
      expect(user.can_create_match?).to be false
    end

    it "returns false for low trust user" do
      user = build(:user, :low_trust)
      expect(user.can_create_match?).to be false
    end
  end

  describe "#regenerate_nonce!" do
    it "changes the nonce" do
      user = create(:user)
      old_nonce = user.nonce
      user.regenerate_nonce!
      expect(user.nonce).not_to eq(old_nonce)
    end
  end
end
