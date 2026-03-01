# frozen_string_literal: true

require "rails_helper"

RSpec.describe Verification, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:status) }
    it { is_expected.to validate_inclusion_of(:status).in_array(%w[pending processing confirmed rejected error]) }
    it { is_expected.to validate_numericality_of(:confidence_score).is_greater_than_or_equal_to(0).is_less_than_or_equal_to(100).allow_nil }
  end

  describe "associations" do
    it { is_expected.to belong_to(:match) }
    it { is_expected.to belong_to(:winner_user).class_name("User").optional }
  end
end
