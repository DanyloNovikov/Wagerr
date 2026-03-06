# frozen_string_literal: true

require "rails_helper"

RSpec.describe AdminUser, type: :model do
  describe "validations" do
    subject { build(:admin_user) }

    it { is_expected.to validate_presence_of(:email) }
  end

  describe "associations" do
    it { is_expected.to have_many(:support_messages).class_name("Support::Message").dependent(:restrict_with_error) }
  end

  describe "role enum" do
    it "defaults to the support role" do
      admin = build(:admin_user)
      expect(admin.role).to eq("support")
    end

    it "recognises the super_admin role value" do
      admin = build(:admin_user, :super_admin)
      expect(admin.role).to eq("super_admin")
    end

    it "recognises the support role value" do
      admin = build(:admin_user, :support)
      expect(admin.role).to eq("support")
    end

    it "exposes a super_admin? predicate" do
      admin = build(:admin_user, :super_admin)
      expect(admin).to be_super_admin
    end

    it "exposes a support? predicate" do
      admin = build(:admin_user, :support)
      expect(admin).to be_support
    end

    it "rejects an invalid role value" do
      admin = build(:admin_user, role: "moderator")
      expect(admin).not_to be_valid
    end

    it "returns both roles via .roles" do
      expect(described_class.roles.keys).to match_array(%w[super_admin support])
    end
  end

  describe "factory" do
    it "creates a valid admin user with default (support) role" do
      expect(build(:admin_user)).to be_valid
    end

    it "creates a valid admin user with :super_admin trait" do
      expect(build(:admin_user, :super_admin)).to be_valid
    end

    it "creates a valid admin user with :support trait" do
      expect(build(:admin_user, :support)).to be_valid
    end
  end
end
