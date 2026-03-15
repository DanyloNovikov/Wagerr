# frozen_string_literal: true

require "rails_helper"

RSpec.describe User, type: :model do
  describe "validations" do
    subject { build(:user) }

    it { is_expected.to validate_presence_of(:starknet_address) }

    it "validates uniqueness of starknet_address" do
      create(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      user = build(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      expect(user).not_to be_valid
      expect(user.errors[:starknet_address]).to include("has already been taken")
    end

    it { is_expected.to validate_length_of(:nickname).is_at_least(2).is_at_most(30).allow_blank }
    it { is_expected.to validate_numericality_of(:trust_score).is_greater_than_or_equal_to(0).is_less_than_or_equal_to(100) }
  end

  describe "associations" do
    it { is_expected.to have_many(:match_players).dependent(:destroy) }
    it { is_expected.to have_many(:matches).through(:match_players) }
    it { is_expected.to have_many(:user_game_settings).dependent(:destroy) }
    it { is_expected.to have_many(:support_tickets).class_name("Support::Ticket").dependent(:destroy) }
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

    it "returns true when trust_score is exactly 30 (boundary)" do
      user = build(:user, banned: false, trust_score: 30)
      expect(user.can_create_match?).to be true
    end

    it "returns false when trust_score is 29 (below boundary)" do
      user = build(:user, banned: false, trust_score: 29)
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

  describe "#short_nonce" do
    it "returns the first 20 characters of the nonce" do
      user = build(:user, nonce: "abcdefghijklmnopqrstuvwxyz1234")

      expect(user.short_nonce).to eq("abcdefghijklmnopqrst")
    end
  end

  describe "#nonce_message" do
    it "returns a starkzeal-prefixed message using the short nonce" do
      user = build(:user, nonce: "abcdefghijklmnopqrstuvwxyz1234")

      expect(user.nonce_message).to eq("starkzeal:abcdefghijklmnopqrst")
    end

    it "fits within 31 ASCII characters for Starknet felt252 compatibility" do
      user = build(:user)

      expect(user.nonce_message.length).to be <= 31
    end
  end

  describe "#admin?" do
    let(:admin_address) { "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7" }

    before do
      allow(Rails.application.credentials).to receive(:dig)
        .with(:admin, :addresses)
        .and_return([ admin_address ])
    end

    it "returns true when the user's address is in the admin list" do
      user = build(:user, starknet_address: admin_address)

      expect(user.admin?).to be(true)
    end

    it "returns false when the user's address is not in the admin list" do
      user = build(:user)

      expect(user.admin?).to be(false)
    end

    it "returns false when admin addresses list is nil" do
      allow(Rails.application.credentials).to receive(:dig)
        .with(:admin, :addresses)
        .and_return(nil)
      user = build(:user, starknet_address: admin_address)

      expect(user.admin?).to be(false)
    end
  end

  describe ".active scope" do
    it "returns users who are not banned" do
      active_user = create(:user, banned: false)
      create(:user, :banned)

      expect(described_class.active).to include(active_user)
    end

    it "excludes banned users" do
      banned_user = create(:user, :banned)

      expect(described_class.active).not_to include(banned_user)
    end
  end

  describe "defaults" do
    let(:user) { described_class.new }

    it "defaults banned to false" do
      expect(user.banned).to be false
    end

    it "defaults trust_score to 100" do
      expect(user.trust_score).to eq(100.0)
    end

    it "defaults matches_won to 0" do
      expect(user.matches_won).to eq(0)
    end

    it "defaults matches_lost to 0" do
      expect(user.matches_lost).to eq(0)
    end

    it "defaults matches_drawn to 0" do
      expect(user.matches_drawn).to eq(0)
    end

    it "defaults total_wagered_wei to '0'" do
      expect(user.total_wagered_wei).to eq("0")
    end

    it "defaults total_won_wei to '0'" do
      expect(user.total_won_wei).to eq("0")
    end
  end

  describe "nonce auto-generation" do
    it "generates nonce on create" do
      user = create(:user)
      expect(user.nonce).to be_present
    end

    it "does not overwrite an existing nonce" do
      user = create(:user, nonce: "custom-nonce-value")
      expect(user.nonce).to eq("custom-nonce-value")
    end
  end

  describe "#abbreviated_address" do
    it "returns first 6 and last 4 chars with ellipsis" do
      user = build(:user, starknet_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7")
      expect(user.abbreviated_address).to eq("0x049d...4dc7")
    end
  end

  describe "nickname boundary values" do
    it "accepts a 2-character nickname" do
      user = build(:user, nickname: "AB")
      expect(user).to be_valid
    end

    it "accepts a 30-character nickname" do
      user = build(:user, nickname: "A" * 30)
      expect(user).to be_valid
    end

    it "rejects a 31-character nickname" do
      user = build(:user, nickname: "A" * 31)
      expect(user).not_to be_valid
    end

    it "rejects a 1-character nickname" do
      user = build(:user, nickname: "A")
      expect(user).not_to be_valid
    end

    it "allows blank nickname" do
      user = build(:user, nickname: "")
      expect(user).to be_valid
    end
  end

  describe "starknet_address edge cases" do
    it "accepts a minimal address (0x1)" do
      user = build(:user, starknet_address: "0x1")
      expect(user).to be_valid
    end
  end
end
