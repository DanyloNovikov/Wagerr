# frozen_string_literal: true

class Ability
  include CanCan::Ability

  def initialize(user)
    return unless user.is_a?(AdminUser)

    if user.super_admin?
      can :manage, :all
    elsif user.support?
      define_support_abilities
    end
  end

  private

  def define_support_abilities
    # Dashboard page
    can :read, ActiveAdmin::Page, name: "Dashboard", namespace_name: "admin"

    # Support tickets — full access (includes custom actions: reply, resolve, close, reopen)
    can :manage, Support::Ticket

    # Read-only access to operational resources
    can :read, [ Match, User, Tournament, Verification, OracleTransaction ]

    # Feature flags — read-only for support (super_admin already gets :manage, :all)
    can :read, FeatureFlag

    # No access to: Treasury (page), Game, Token, Provider, Chain, AdminUser, FeatureFlag management
  end
end
