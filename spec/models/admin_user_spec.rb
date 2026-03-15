# frozen_string_literal: true

require "rails_helper"

RSpec.describe AdminUser, type: :model do
  describe "validations" do
    subject { build(:admin_user) }

    it { is_expected.to validate_presence_of(:email) }

    it "validates email uniqueness" do
      create(:admin_user, email: "taken@example.com")
      duplicate = build(:admin_user, email: "taken@example.com")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:email]).to include("has already been taken")
    end

    it "rejects an invalid email format" do
      admin = build(:admin_user, email: "not-an-email")
      expect(admin).not_to be_valid
      expect(admin.errors[:email]).to be_present
    end

    it "rejects a password shorter than the minimum length" do
      admin = build(:admin_user, password: "short", password_confirmation: "short")
      expect(admin).not_to be_valid
      expect(admin.errors[:password]).to be_present
    end

    it "accepts a valid password meeting the minimum length" do
      admin = build(:admin_user, password: "validpassword", password_confirmation: "validpassword")
      expect(admin).to be_valid
    end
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

    it "provides scope .super_admin" do
      sa = create(:admin_user, :super_admin)
      _support = create(:admin_user, :support)
      expect(described_class.super_admin).to contain_exactly(sa)
    end

    it "provides scope .support" do
      _sa = create(:admin_user, :super_admin)
      support = create(:admin_user, :support)
      expect(described_class.support).to contain_exactly(support)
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

  describe "Devise modules" do
    it "is lockable" do
      admin = create(:admin_user)
      expect(admin).to respond_to(:lock_access!)
      expect(admin).to respond_to(:unlock_access!)
    end

    it "is timeoutable" do
      expect(described_class.timeout_in).to be_a(ActiveSupport::Duration)
    end
  end

  describe "support_messages polymorphic association" do
    it "uses sender polymorphic type" do
      admin = create(:admin_user)
      user = create(:user)
      ticket = create(:support_ticket, user: user)
      message = Support::Message.create!(
        ticket: ticket,
        sender: admin,
        body: "Admin reply"
      )
      expect(message.sender_type).to eq("AdminUser")
      expect(admin.support_messages).to include(message)
    end
  end
end
