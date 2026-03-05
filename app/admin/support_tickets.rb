# frozen_string_literal: true

ActiveAdmin.register Support::Ticket, as: "SupportTicket" do
  menu label: "Support", priority: 8

  config.sort_order = "updated_at_desc"

  permit_params :status

  controller do
    def scoped_collection
      super.includes(:user, :match, :messages)
    end
  end

  scope :all
  scope("Open") { |s| s.where(status: "open") }
  scope("In Progress") { |s| s.where(status: "in_progress") }
  scope("Resolved") { |s| s.where(status: "resolved") }
  scope("Closed") { |s| s.where(status: "closed") }

  filter :user_id
  filter :status, as: :select, collection: %w[open in_progress resolved closed]
  filter :subject
  filter :created_at

  index do
    selectable_column
    id_column
    column :subject
    column :user do |t|
      link_to t.user.display_name, admin_user_path(t.user)
    end
    column :status do |t|
      status_tag t.status, class: case t.status
                                  when "open" then "warning"
                                  when "in_progress" then "default"
                                  when "resolved" then "ok"
                                  when "closed" then "default"
                                  end
    end
    column("Messages") { |t| t.messages.size }
    column("Match") { |t| t.match ? link_to("##{t.match_id}", admin_match_path(t.match)) : "-" }
    column :updated_at
    actions
  end

  show do
    attributes_table do
      row :id
      row :subject
      row :status do |t|
        status_tag t.status
      end
      row :user do |t|
        link_to t.user.display_name, admin_user_path(t.user)
      end
      row("Wallet") { |t| t.user.starknet_address }
      row("Trust Score") { |t| t.user.trust_score }
      row :match do |t|
        t.match ? link_to("Match ##{t.match_id}", admin_match_path(t.match)) : "N/A"
      end
      row :created_at
      row :updated_at
    end

    panel "Conversation", id: "support-conversation" do
      div id: "support-messages-#{resource.id}", class: "support-conversation" do
        resource.messages.order(:created_at).each do |msg|
          div class: "support-msg #{msg.from_admin? ? 'support-msg-admin' : 'support-msg-user'}" do
            div class: "support-msg-header" do
              strong msg.from_admin? ? "Support" : resource.user.display_name
              span class: "support-msg-time" do
                msg.created_at.strftime("%Y-%m-%d %H:%M")
              end
            end
            para msg.body, class: "support-msg-body"
          end
        end
      end
    end

    panel "Reply" do
      render partial: "admin/support_tickets/reply_form", locals: { ticket: resource }
    end

    active_admin_comments
  end

  member_action :reply, method: :post do
    body = params[:body].to_s.strip
    if body.blank?
      redirect_to admin_support_ticket_path(resource), alert: "Reply cannot be blank"
      return
    end

    message = Support::MessageCreator.new(
      ticket: resource,
      sender: current_admin_user,
      body: body
    ).call

    ActionCable.server.broadcast(
      "support_ticket_#{resource.id}",
      Support::MessageSerializer.new(message).as_json
    )
    ActionCable.server.broadcast(
      "support_admin",
      { type: "new_message", ticket: Support::TicketSummarySerializer.new(resource.reload).as_json }
    )

    redirect_to admin_support_ticket_path(resource), notice: "Reply sent"
  rescue Support::MessageCreator::TicketClosedError
    redirect_to admin_support_ticket_path(resource), alert: "Cannot reply to a closed or resolved ticket"
  end

  member_action :resolve_ticket, method: :put do
    resource.resolve!
    ActionCable.server.broadcast("support_ticket_#{resource.id}", { type: "status_change", status: resource.status })
    ActionCable.server.broadcast("support_admin", { type: "ticket_resolved", ticket_id: resource.id })
    redirect_to admin_support_ticket_path(resource), notice: "Ticket resolved"
  rescue AASM::InvalidTransition
    redirect_to admin_support_ticket_path(resource), alert: "Cannot resolve ticket from its current state"
  end

  member_action :close_ticket, method: :put do
    resource.close!
    ActionCable.server.broadcast("support_ticket_#{resource.id}", { type: "status_change", status: resource.status })
    ActionCable.server.broadcast("support_admin", { type: "ticket_closed", ticket_id: resource.id })
    redirect_to admin_support_ticket_path(resource), notice: "Ticket closed"
  rescue AASM::InvalidTransition
    redirect_to admin_support_ticket_path(resource), alert: "Cannot close ticket from its current state"
  end

  member_action :reopen_ticket, method: :put do
    resource.reopen!
    ActionCable.server.broadcast("support_ticket_#{resource.id}", { type: "status_change", status: resource.status })
    redirect_to admin_support_ticket_path(resource), notice: "Ticket reopened"
  rescue AASM::InvalidTransition
    redirect_to admin_support_ticket_path(resource), alert: "Cannot reopen ticket from its current state"
  end

  collection_action :open_count, method: :get do
    render json: { count: Support::Ticket.where(status: "open").count }
  end

  action_item :resolve, only: :show, if: -> { resource.open? || resource.in_progress? } do
    link_to "Resolve", resolve_ticket_admin_support_ticket_path(resource), method: :put
  end

  action_item :close_it, only: :show, if: -> { !resource.closed? } do
    link_to "Close", close_ticket_admin_support_ticket_path(resource), method: :put
  end

  action_item :reopen, only: :show, if: -> { resource.resolved? || resource.closed? } do
    link_to "Reopen", reopen_ticket_admin_support_ticket_path(resource), method: :put
  end
end
