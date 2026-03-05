# frozen_string_literal: true

require "rails_helper"

RSpec.describe Support::TicketCreationValidator do
  subject(:validator) { described_class.new }

  let(:user) { create(:user) }

  # Build params that pass every rule
  def valid_params(overrides = {})
    {
      user: user,
      subject: "My game is broken",
      initial_body: "Please look into this for me.",
      match_id: nil
    }.merge(overrides)
  end

  describe "#validate!" do
    context "with fully valid params" do
      it "returns true" do
        expect(validator.validate!(valid_params)).to be true
      end
    end

    # -------------------------------------------------------------------------
    # Authentication rule — raises immediately (guard)
    # -------------------------------------------------------------------------
    context "when user is nil" do
      it "raises ValidationError with base authentication message" do
        expect { validator.validate!(valid_params(user: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:base]).to include("Authentication required")
          end
      end
    end

    # -------------------------------------------------------------------------
    # One active ticket limit rule
    # -------------------------------------------------------------------------
    context "when user already has an open ticket" do
      before { create(:support_ticket, user: user, status: "open") }

      it "raises ValidationError with the duplicate ticket message" do
        expect { validator.validate!(valid_params) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:base]).to include("You already have an open support ticket")
          end
      end
    end

    context "when user already has an in_progress ticket" do
      before { create(:support_ticket, user: user, status: "in_progress") }

      it "raises ValidationError" do
        expect { validator.validate!(valid_params) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:base]).to include("You already have an open support ticket")
          end
      end
    end

    context "when user has only a resolved ticket" do
      before { create(:support_ticket, user: user, status: "resolved") }

      it "does not raise" do
        expect { validator.validate!(valid_params) }.not_to raise_error
      end
    end

    context "when user has only a closed ticket" do
      before { create(:support_ticket, user: user, status: "closed") }

      it "does not raise" do
        expect { validator.validate!(valid_params) }.not_to raise_error
      end
    end

    # -------------------------------------------------------------------------
    # Subject presence rule
    # -------------------------------------------------------------------------
    context "when subject is nil" do
      it "raises ValidationError for missing subject" do
        expect { validator.validate!(valid_params(subject: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:subject]).to eq("Subject is required")
          end
      end
    end

    context "when subject is blank" do
      it "raises ValidationError for missing subject" do
        expect { validator.validate!(valid_params(subject: "")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:subject]).to eq("Subject is required")
          end
      end
    end

    # -------------------------------------------------------------------------
    # Subject length rule (min: 5, max: 255)
    # -------------------------------------------------------------------------
    context "when subject is shorter than 5 characters" do
      it "raises ValidationError with the length message" do
        expect { validator.validate!(valid_params(subject: "Hi")) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:subject]).to include("Subject must be between 5 and 255 characters")
          end
      end
    end

    context "when subject is exactly 5 characters (lower boundary)" do
      it "does not raise" do
        expect { validator.validate!(valid_params(subject: "A" * 5)) }.not_to raise_error
      end
    end

    context "when subject is exactly 255 characters (upper boundary)" do
      it "does not raise" do
        expect { validator.validate!(valid_params(subject: "A" * 255)) }.not_to raise_error
      end
    end

    context "when subject exceeds 255 characters" do
      it "raises ValidationError with the length message" do
        expect { validator.validate!(valid_params(subject: "A" * 256)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:subject]).to include("Subject must be between 5 and 255 characters")
          end
      end
    end

    # -------------------------------------------------------------------------
    # initial_body presence and length rules
    # -------------------------------------------------------------------------
    context "when initial_body is nil" do
      it "raises ValidationError for missing message body" do
        expect { validator.validate!(valid_params(initial_body: nil)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:initial_body]).to eq("Message body is required")
          end
      end
    end

    context "when initial_body exceeds 4000 characters" do
      it "raises ValidationError with the length message" do
        expect { validator.validate!(valid_params(initial_body: "A" * 4001)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:initial_body]).to include("Message must be between 1 and 4000 characters")
          end
      end
    end

    # -------------------------------------------------------------------------
    # match_id rule — must belong to the authenticated user
    # -------------------------------------------------------------------------
    context "when match_id is nil" do
      it "does not raise" do
        expect { validator.validate!(valid_params(match_id: nil)) }.not_to raise_error
      end
    end

    context "when match_id references a match the user participates in" do
      let(:game)    { create(:game) }
      let(:token)   { create(:token) }
      let!(:match)  do
        m = create(:match, game: game, token: token)
        create(:match_player, match: m, user: user, role: "creator")
        m
      end

      it "does not raise" do
        expect { validator.validate!(valid_params(match_id: match.id)) }.not_to raise_error
      end
    end

    context "when match_id references a match the user does not participate in" do
      let(:other_user) { create(:user) }
      let(:game)       { create(:game) }
      let(:token)      { create(:token) }
      let!(:match) do
        m = create(:match, game: game, token: token)
        create(:match_player, match: m, user: other_user, role: "creator")
        m
      end

      it "raises ValidationError with match error" do
        expect { validator.validate!(valid_params(match_id: match.id)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:match_id]).to eq("Match not found or does not belong to you")
          end
      end
    end

    context "when match_id references a non-existent match" do
      it "raises ValidationError with match error" do
        expect { validator.validate!(valid_params(match_id: 999_999)) }
          .to raise_error(BaseValidator::ValidationError) do |err|
            expect(err.field_errors[:match_id]).to eq("Match not found or does not belong to you")
          end
      end
    end
  end

  describe "#valid?" do
    it "returns true for valid params without raising" do
      expect(validator.valid?(valid_params)).to be true
    end

    it "returns false and populates errors for a blank subject" do
      validator.valid?(valid_params(subject: ""))
      expect(validator.errors[:subject]).to eq("Subject is required")
    end

    # The guard rule raises immediately even in #valid? when user is nil
    it "propagates ValidationError when user is nil (guard rule raises early)" do
      expect { validator.valid?(valid_params(user: nil)) }
        .to raise_error(BaseValidator::ValidationError)
    end
  end
end
