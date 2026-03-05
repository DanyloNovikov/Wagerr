# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::TicketCreator do
  let(:user) { create(:user) }

  def call(overrides = {})
    described_class.new(
      user: user,
      subject: "I need help with my match",
      initial_body: "Please look into this issue.",
      **overrides
    ).call
  end

  describe "#call" do
    # -------------------------------------------------------------------------
    # Happy path — ticket + initial message created atomically
    # -------------------------------------------------------------------------
    it "creates a persisted Support::Ticket" do
      expect { call }.to change(Support::Ticket, :count).by(1)
    end

    it "creates an initial Support::Message linked to the ticket" do
      expect { call }.to change(Support::Message, :count).by(1)
    end

    it "returns the newly created ticket" do
      result = call
      expect(result).to be_a(Support::Ticket)
      expect(result).to be_persisted
    end

    it "strips leading and trailing whitespace from subject" do
      result = call(subject: "  Help me please  ")
      expect(result.subject).to eq("Help me please")
    end

    it "assigns the user to the ticket" do
      result = call
      expect(result.user).to eq(user)
    end

    it "sets the initial ticket status to open" do
      result = call
      expect(result).to be_open
    end

    it "creates the initial message with the correct body, stripped of whitespace" do
      call(initial_body: "  Some body text  ")
      message = Support::Message.last
      expect(message.body).to eq("Some body text")
    end

    it "creates the initial message with the user as sender" do
      call
      message = Support::Message.last
      expect(message.sender).to eq(user)
    end

    # -------------------------------------------------------------------------
    # Optional match_id — must belong to the requesting user via match_players
    # -------------------------------------------------------------------------
    it "associates a match when match_id belongs to the user" do
      game  = create(:game)
      token = create(:token)
      match = create(:match, game: game, token: token)
      create(:match_player, match: match, user: user, role: "creator")

      result = call(match_id: match.id)
      expect(result.match_id).to eq(match.id)
    end

    it "creates the ticket without a match when match_id is nil" do
      result = call(match_id: nil)
      expect(result.match_id).to be_nil
    end

    it "ignores a blank match_id (treats as nil)" do
      result = call(match_id: "")
      expect(result.match_id).to be_nil
    end

    # -------------------------------------------------------------------------
    # Validation failure paths
    # -------------------------------------------------------------------------
    it "raises ValidationError when user is nil" do
      expect {
        described_class.new(user: nil, subject: "Valid subject", initial_body: "Body.").call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "does not create any records when user is nil" do
      expect {
        begin
          described_class.new(user: nil, subject: "My subject", initial_body: "Some body.").call
        rescue BaseValidator::ValidationError
          nil
        end
      }.to change(Support::Ticket, :count).by(0).and change(Support::Message, :count).by(0) # rubocop:disable RSpec/ChangeByZero
    end

    it "raises ValidationError when user already has an active ticket" do
      create(:support_ticket, user: user, status: "open")
      expect { call }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises ValidationError when subject is blank" do
      expect {
        described_class.new(user: user, subject: "", initial_body: "Body.").call
      }.to raise_error(BaseValidator::ValidationError) do |err|
        expect(err.field_errors[:subject]).to be_present
      end
    end

    it "raises ValidationError when subject is too short" do
      expect {
        described_class.new(user: user, subject: "Hi", initial_body: "Body.").call
      }.to raise_error(BaseValidator::ValidationError)
    end

    it "raises ValidationError when match_id references a match the user does not participate in" do
      other_user = create(:user)
      game       = create(:game)
      token      = create(:token)
      match      = create(:match, game: game, token: token)
      create(:match_player, match: match, user: other_user, role: "creator")

      expect {
        described_class.new(user: user, subject: "Valid subject", initial_body: "Body.", match_id: match.id).call
      }.to raise_error(BaseValidator::ValidationError) do |err|
        expect(err.field_errors[:match_id]).to eq("Match not found or does not belong to you")
      end
    end

    it "raises ValidationError when match_id references a non-existent match" do
      expect {
        described_class.new(user: user, subject: "Valid subject", initial_body: "Body.", match_id: 999_999).call
      }.to raise_error(BaseValidator::ValidationError) do |err|
        expect(err.field_errors[:match_id]).to eq("Match not found or does not belong to you")
      end
    end
  end
end
