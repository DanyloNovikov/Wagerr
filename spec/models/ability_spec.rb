# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ability, type: :model do
  subject(:ability) { described_class.new(admin_user) }


  describe "when user is nil" do
    let(:admin_user) { nil }

    it "cannot manage anything" do
      expect(ability.can?(:manage, :all)).to be false
    end

    it "cannot read any resource" do
      expect(ability.can?(:read, Match)).to be false
    end
  end

  describe "when user is not an AdminUser" do
    let(:admin_user) { build(:user) }

    it "cannot read Match" do
      expect(ability.can?(:read, Match)).to be false
    end

    it "cannot manage anything" do
      expect(ability.can?(:manage, :all)).to be false
    end
  end


  def admin_page(page_name)
    namespace_stub = Struct.new(:name, :module_name).new("admin", nil)
    ActiveAdmin::Page.new(namespace_stub, page_name, {})
  end


  describe "super_admin role" do
    let(:admin_user) { build(:admin_user, :super_admin) }

    it "can manage all resources" do
      expect(ability.can?(:manage, :all)).to be true
    end

    it "can manage Match" do
      expect(ability.can?(:manage, Match)).to be true
    end

    it "can manage User" do
      expect(ability.can?(:manage, User)).to be true
    end

    it "can manage Tournament" do
      expect(ability.can?(:manage, Tournament)).to be true
    end

    it "can manage Verification" do
      expect(ability.can?(:manage, Verification)).to be true
    end

    it "can manage OracleTransaction" do
      expect(ability.can?(:manage, OracleTransaction)).to be true
    end

    it "can manage Support::Ticket" do
      expect(ability.can?(:manage, Support::Ticket)).to be true
    end

    it "can manage Game" do
      expect(ability.can?(:manage, Game)).to be true
    end

    it "can manage Token" do
      expect(ability.can?(:manage, Token)).to be true
    end

    it "can manage Provider" do
      expect(ability.can?(:manage, Provider)).to be true
    end

    it "can manage Chain" do
      expect(ability.can?(:manage, Chain)).to be true
    end

    it "can manage AdminUser" do
      expect(ability.can?(:manage, AdminUser)).to be true
    end

    it "can read the Dashboard page" do
      expect(ability.can?(:read, admin_page("Dashboard"))).to be true
    end

    it "can read the Treasury page" do
      expect(ability.can?(:read, admin_page("Treasury"))).to be true
    end

    it "can cancel_match on Match" do
      expect(ability.can?(:cancel_match, Match)).to be true
    end

    it "can resolve_dispute on Match" do
      expect(ability.can?(:resolve_dispute, Match)).to be true
    end

    it "can manage FeatureFlag" do
      expect(ability.can?(:manage, FeatureFlag)).to be true
    end
  end


  describe "support role" do
    let(:admin_user) { build(:admin_user, :support) }

    describe "Dashboard page" do
      it "can read the Dashboard page" do
        expect(ability.can?(:read, admin_page("Dashboard"))).to be true
      end
    end

    describe "Treasury page" do
      it "cannot read the Treasury page" do
        expect(ability.can?(:read, admin_page("Treasury"))).to be false
      end
    end

    describe "read-only access" do
      it "can read Match" do
        expect(ability.can?(:read, Match)).to be true
      end

      it "can read User" do
        expect(ability.can?(:read, User)).to be true
      end

      it "can read Tournament" do
        expect(ability.can?(:read, Tournament)).to be true
      end

      it "can read Verification" do
        expect(ability.can?(:read, Verification)).to be true
      end

      it "can read OracleTransaction" do
        expect(ability.can?(:read, OracleTransaction)).to be true
      end

      it "can read FeatureFlag" do
        expect(ability.can?(:read, FeatureFlag)).to be true
      end
    end

    describe "FeatureFlag restrictions" do
      it "cannot update FeatureFlag" do
        expect(ability.can?(:update, FeatureFlag)).to be false
      end

      it "cannot destroy FeatureFlag" do
        expect(ability.can?(:destroy, FeatureFlag)).to be false
      end

      it "cannot manage FeatureFlag" do
        expect(ability.can?(:manage, FeatureFlag)).to be false
      end
    end

    describe "Support::Ticket management" do
      it "can manage Support::Ticket" do
        expect(ability.can?(:manage, Support::Ticket)).to be true
      end

      it "can reply to a Support::Ticket" do
        expect(ability.can?(:reply, Support::Ticket)).to be true
      end

      it "can resolve_ticket a Support::Ticket" do
        expect(ability.can?(:resolve_ticket, Support::Ticket)).to be true
      end

      it "can close_ticket a Support::Ticket" do
        expect(ability.can?(:close_ticket, Support::Ticket)).to be true
      end

      it "can reopen_ticket a Support::Ticket" do
        expect(ability.can?(:reopen_ticket, Support::Ticket)).to be true
      end

      it "can read open_count on Support::Ticket" do
        expect(ability.can?(:open_count, Support::Ticket)).to be true
      end
    end

    describe "destructive Match actions" do
      it "cannot cancel_match" do
        expect(ability.can?(:cancel_match, Match)).to be false
      end

      it "cannot resolve_dispute" do
        expect(ability.can?(:resolve_dispute, Match)).to be false
      end

      it "cannot create Match" do
        expect(ability.can?(:create, Match)).to be false
      end

      it "cannot update Match" do
        expect(ability.can?(:update, Match)).to be false
      end

      it "cannot destroy Match" do
        expect(ability.can?(:destroy, Match)).to be false
      end
    end

    describe "destructive User actions" do
      it "cannot ban a User" do
        expect(ability.can?(:ban, User)).to be false
      end

      it "cannot unban a User" do
        expect(ability.can?(:unban, User)).to be false
      end

      it "cannot create User" do
        expect(ability.can?(:create, User)).to be false
      end

      it "cannot update User" do
        expect(ability.can?(:update, User)).to be false
      end

      it "cannot destroy User" do
        expect(ability.can?(:destroy, User)).to be false
      end
    end

    describe "restricted resources" do
      it "cannot read Game" do
        expect(ability.can?(:read, Game)).to be false
      end

      it "cannot manage Game" do
        expect(ability.can?(:manage, Game)).to be false
      end

      it "cannot read Token" do
        expect(ability.can?(:read, Token)).to be false
      end

      it "cannot manage Token" do
        expect(ability.can?(:manage, Token)).to be false
      end

      it "cannot read Provider" do
        expect(ability.can?(:read, Provider)).to be false
      end

      it "cannot manage Provider" do
        expect(ability.can?(:manage, Provider)).to be false
      end

      it "cannot read Chain" do
        expect(ability.can?(:read, Chain)).to be false
      end

      it "cannot manage Chain" do
        expect(ability.can?(:manage, Chain)).to be false
      end

      it "cannot read AdminUser" do
        expect(ability.can?(:read, AdminUser)).to be false
      end

      it "cannot manage AdminUser" do
        expect(ability.can?(:manage, AdminUser)).to be false
      end
    end

    describe "Tournament restrictions" do
      it "can read Tournament" do
        expect(ability.can?(:read, Tournament)).to be true
      end

      it "cannot create Tournament" do
        expect(ability.can?(:create, Tournament)).to be false
      end

      it "cannot destroy Tournament" do
        expect(ability.can?(:destroy, Tournament)).to be false
      end

      it "cannot manage Tournament" do
        expect(ability.can?(:manage, Tournament)).to be false
      end
    end
  end
end
