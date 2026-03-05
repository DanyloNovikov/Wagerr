# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::Message, type: :model do
  let(:user)    { create(:user) }
  let(:admin)   { create(:admin_user) }
  let(:ticket)  { create(:support_ticket, user: user) }

  # ---------------------------------------------------------------------------
  # Associations
  # ---------------------------------------------------------------------------
  describe "associations" do
    it { expect(described_class.new).to belong_to(:ticket).class_name("Support::Ticket")
                                          .with_foreign_key(:support_ticket_id)
                                          .inverse_of(:messages) }

    it { is_expected.to belong_to(:sender) }
  end

  # ---------------------------------------------------------------------------
  # Validations
  # ---------------------------------------------------------------------------
  describe "validations" do
    it { is_expected.to validate_presence_of(:body) }
    it { is_expected.to validate_length_of(:body).is_at_most(4000) }
  end

  # ---------------------------------------------------------------------------
  # Immutability — before_update raises ReadOnlyRecord
  # ---------------------------------------------------------------------------
  describe "immutability" do
    let(:message) { create(:support_message, ticket: ticket, sender: user, body: "Original body.") }

    it "raises ActiveRecord::ReadOnlyRecord on update" do
      expect { message.update!(body: "Changed body.") }
        .to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it "does not mutate the record in the database" do
      message.update!(body: "Changed body.") rescue ActiveRecord::ReadOnlyRecord
      expect(message.reload.body).to eq("Original body.")
    end
  end

  # ---------------------------------------------------------------------------
  # Polymorphic sender predicate helpers
  # ---------------------------------------------------------------------------
  describe "#from_admin?" do
    it "returns true when sender_type is AdminUser" do
      message = create(:support_message, :from_admin, ticket: ticket)
      expect(message.from_admin?).to be true
    end

    it "returns false when sender_type is User" do
      message = create(:support_message, ticket: ticket, sender: user)
      expect(message.from_admin?).to be false
    end
  end

  describe "#from_user?" do
    it "returns true when sender_type is User" do
      message = create(:support_message, ticket: ticket, sender: user)
      expect(message.from_user?).to be true
    end

    it "returns false when sender_type is AdminUser" do
      message = create(:support_message, :from_admin, ticket: ticket)
      expect(message.from_user?).to be false
    end
  end

  # ---------------------------------------------------------------------------
  # Polymorphic sender — both types persist correctly
  # ---------------------------------------------------------------------------
  describe "polymorphic sender" do
    it "stores sender_type as 'User' for a user sender" do
      message = create(:support_message, ticket: ticket, sender: user)
      expect(message.reload.sender_type).to eq("User")
      expect(message.sender).to eq(user)
    end

    it "stores sender_type as 'AdminUser' for an admin sender" do
      message = create(:support_message, :from_admin, ticket: ticket)
      expect(message.reload.sender_type).to eq("AdminUser")
      expect(message.sender).to be_a(AdminUser)
    end
  end
end
