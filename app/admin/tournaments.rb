# frozen_string_literal: true

ActiveAdmin.register Tournament do
  menu priority: 6

  permit_params :title, :status, :private

  controller do
    def scoped_collection
      super.includes(:game, :token, :creator, :winner, :tournament_participants)
    end
  end

  scope :all
  scope("Registration") { |s| s.where(status: "registration") }
  scope("In Progress") { |s| s.where(status: "in_progress") }
  scope("Completed") { |s| s.where(status: "completed") }
  scope("Cancelled") { |s| s.where(status: "cancelled") }

  filter :game
  filter :status, as: :select, collection: Tournament.aasm.states.map { |s| [ s.name.to_s.humanize, s.name ] }
  filter :title
  filter :creator_id
  filter :created_at

  index do
    selectable_column
    id_column
    column :title
    column :game
    column :status do |t|
      status_tag t.status, class: case t.status
                                  when "completed" then "ok"
                                  when "cancelled" then "error"
                                  when "in_progress" then "warning"
                                  else "default"
                                  end
    end
    column("Players") { |t| "#{t.tournament_participants.size}/#{t.max_participants}" }
    column(:entry_fee) { |t| t.entry_fee_display }
    column :current_round
    column :total_rounds
    column(:creator) { |t| link_to t.creator.display_name, admin_user_path(t.creator) }
    column(:winner) { |t| t.winner ? link_to(t.winner.display_name, admin_user_path(t.winner)) : "-" }
    column :created_at
    actions
  end

  show do
    chain = Chain.current

    attributes_table do
      row :id
      row :title
      row :game
      row :status do |t|
        status_tag t.status
      end
      row(:creator) { |t| link_to t.creator.display_name, admin_user_path(t.creator) }
      row(:winner) { |t| t.winner ? link_to(t.winner.display_name, admin_user_path(t.winner)) : "N/A" }
      row :token do |t|
        link_to "#{t.token.code} (#{t.token.name})", admin_token_path(t.token)
      end
      row :entry_fee_display
      row :prize_pool_wei
      row :commission_rate
      row :max_participants
      row(:participants) { |t| t.tournament_participants.size }
      row :current_round
      row :total_rounds
      row :private
      row :invite_code
      row :started_at
      row :completed_at
      row :created_at
    end

    panel "Participants" do
      table_for resource.tournament_participants.includes(:user).order(:seed) do
        column :seed
        column(:user) { |tp| link_to tp.user.display_name, admin_user_path(tp.user) }
        column :in_game_name
        column :deposited do |tp|
          status_tag tp.deposited? ? "Yes" : "No", class: tp.deposited? ? "ok" : "error"
        end
        column :deposit_tx_hash do |tp|
          if tp.deposit_tx_hash.present? && chain&.explorer_url.present?
            link_to "#{tp.deposit_tx_hash[0..15]}...", "#{chain.explorer_url}/tx/#{tp.deposit_tx_hash}",
              target: "_blank", rel: "noopener"
          elsif tp.deposit_tx_hash.present?
            "#{tp.deposit_tx_hash[0..15]}..."
          else
            "-"
          end
        end
        column :eliminated_at_round
        column :created_at
      end
    end

    panel "Bracket" do
      rounds = resource.tournament_matches.includes(
        :match, :player1_participant, :player2_participant, :winner_participant
      ).order(:round_number, :slot_number).group_by(&:round_number)

      if rounds.any?
        rounds.each do |round_num, matches|
          h4 "Round #{round_num}", style: "margin: 16px 0 8px; font-weight: 600; color: #374151;"
          table_for matches do
            column(:slot) { |tm| "Slot #{tm.slot_number}" }
            column(:player1) do |tm|
              if tm.player1_participant
                name = tm.player1_participant.user.display_name rescue tm.player1_participant.in_game_name
                tm.winner_participant_id == tm.player1_participant_id ? strong { name } : text_node(name)
              else
                span "TBD", style: "color: #9ca3af;"
              end
            end
            column(:vs) { |_| "vs" }
            column(:player2) do |tm|
              if tm.player2_participant
                name = tm.player2_participant.user.display_name rescue tm.player2_participant.in_game_name
                tm.winner_participant_id == tm.player2_participant_id ? strong { name } : text_node(name)
              else
                span(tm.bye? ? "BYE" : "TBD", style: "color: #9ca3af;")
              end
            end
            column(:match) do |tm|
              tm.match ? link_to("Match ##{tm.match_id}", admin_match_path(tm.match_id)) : "-"
            end
            column(:winner) do |tm|
              if tm.winner_participant
                status_tag tm.winner_participant.user.display_name, class: "ok"
              else
                "-"
              end
            end
          end
        end
      else
        div style: "padding: 24px; text-align: center; color: #9ca3af;" do
          text_node "Bracket not generated yet"
        end
      end
    end
  end

  member_action :cancel_tournament, method: :put do
    authorize! :cancel_tournament, resource
    ActiveRecord::Base.transaction do
      resource.with_lock do
        resource.cancel!
      end
    end
    redirect_to admin_tournament_path(resource), notice: "Tournament cancelled"
  rescue AASM::InvalidTransition
    redirect_to admin_tournament_path(resource), alert: "Cannot cancel tournament from its current state"
  end

  action_item :cancel, only: :show, if: -> { resource.may_cancel? && can?(:cancel_tournament, resource) } do
    link_to "Cancel Tournament", cancel_tournament_admin_tournament_path(resource), method: :put,
      data: { confirm: "Cancel this tournament? Refunds will need to be processed if deposits exist." }
  end
end
