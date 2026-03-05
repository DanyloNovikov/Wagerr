# frozen_string_literal: true

require "rails_helper"

RSpec.describe GameDefaultUpdater do
  let(:user) { create(:user) }
  let(:game) { create(:game) }

  describe ".call" do
    context "when no setting exists yet" do
      it "creates a new UserGameSetting with the supplied in-game name" do
        expect {
          described_class.call(user: user, game: game, in_game_name: "player1")
        }.to change { user.user_game_settings.count }.from(0).to(1)
      end

      it "persists the correct in-game name" do
        described_class.call(user: user, game: game, in_game_name: "player1")
        expect(user.user_game_settings.find_by(game: game).default_in_game_name).to eq("player1")
      end
    end

    context "when a setting already exists with a different name" do
      before do
        described_class.call(user: user, game: game, in_game_name: "old_name")
      end

      it "updates the existing setting to the new name" do
        described_class.call(user: user, game: game, in_game_name: "new_name")
        expect(user.user_game_settings.find_by(game: game).default_in_game_name).to eq("new_name")
      end

      it "does not create an additional setting record" do
        expect {
          described_class.call(user: user, game: game, in_game_name: "new_name")
        }.not_to change { user.user_game_settings.count }
      end
    end

    context "when the in-game name is unchanged" do
      before do
        described_class.call(user: user, game: game, in_game_name: "same_name")
      end

      it "returns nil without persisting any change" do
        setting = user.user_game_settings.find_by(game: game)
        # Confirm it would return early by checking updated_at does not change.
        original_updated_at = setting.updated_at

        freeze_time do
          result = described_class.call(user: user, game: game, in_game_name: "same_name")
          expect(result).to be_nil
        end
      end

      it "does not change the updated_at timestamp on the existing setting" do
        setting = user.user_game_settings.find_by!(game: game)
        original_updated_at = setting.updated_at

        freeze_time do
          described_class.call(user: user, game: game, in_game_name: "same_name")
          expect(user.user_game_settings.find_by!(game: game).updated_at).to eq(original_updated_at)
        end
      end
    end

    context "when game is nil" do
      it "returns nil immediately without touching the database" do
        expect {
          result = described_class.call(user: user, game: nil, in_game_name: "player1")
          expect(result).to be_nil
        }.not_to change { user.user_game_settings.count }
      end
    end

    context "when in_game_name is blank" do
      it "returns nil immediately for an empty string" do
        expect {
          result = described_class.call(user: user, game: game, in_game_name: "")
          expect(result).to be_nil
        }.not_to change { user.user_game_settings.count }
      end

      it "returns nil immediately for nil in_game_name" do
        expect {
          result = described_class.call(user: user, game: game, in_game_name: nil)
          expect(result).to be_nil
        }.not_to change { user.user_game_settings.count }
      end
    end
  end
end
