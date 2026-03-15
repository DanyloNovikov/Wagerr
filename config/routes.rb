# frozen_string_literal: true

Rails.application.routes.draw do
  devise_for :admin_users, ActiveAdmin::Devise.config
  ActiveAdmin.routes(self)

  # Job queue dashboard (super_admin only)
  authenticate :admin_user, ->(u) { u.super_admin? } do
    mount MissionControl::Jobs::Engine, at: "/admin/jobs"
  end

  # Auth (JSON for wallet JS)
  post "auth/nonce",  to: "auth#nonce"
  post "auth/verify", to: "auth#verify"
  delete "auth/logout", to: "auth#logout"

  # Current user (JSON for Stimulus)
  get   "me",         to: "users#me"
  patch "me",         to: "users#update_me"
  get   "me/matches",    to: "matches#my_matches"
  get   "me/game-stats", to: "users#game_stats"

  # Matches
  resources :matches, only: [ :index, :show, :create ] do
    collection do
      post :validate
    end
    member do
      post :join
      post :cancel
      post :confirm_deposit
      post :surrender
    end
  end

  # Invite links for private matches
  get "invite/:code", to: "matches#show_by_invite", as: :match_invite

  # Tournaments
  resources :tournaments, only: [ :index, :show, :create ] do
    collection do
      post :validate
    end
    member do
      post :register
      post :cancel
    end
  end
  get "tournament-invite/:code", to: "tournaments#show_by_invite", as: :tournament_invite

  # Support (user-facing JSON API)
  namespace :support do
    resource :ticket, only: [ :show, :create ] do
      post :close
      post :reopen
    end
  end

  # Support page
  get "support", to: "pages#support"

  # Prices (cached CoinGecko proxy)
  get "prices", to: "prices#index"

  # Pages
  root "matches#index"
  get "lobby",        to: "matches#index"
  get "home",         to: "pages#home"
  get "profile",      to: "pages#profile"
  get "my-matches",   to: "pages#my_matches"
  get "create-match",      to: "pages#create_match"
  get "create-tournament", to: "pages#create_tournament", as: :create_tournament

  # Health check
  get "up" => "rails/health#show", as: :rails_health_check
end
