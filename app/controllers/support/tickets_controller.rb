# frozen_string_literal: true

class Support::TicketsController < ApplicationController
  include JwtAuthenticatable

  skip_forgery_protection only: [ :show, :create, :close, :reopen ]
  before_action :authenticate_user_from_token!, only: [ :show, :create, :close, :reopen ]
  before_action :set_ticket, only: [ :close, :reopen ]

  # GET /support/ticket
  def show
    ticket = current_jwt_user.support_tickets.active.includes(:messages).first

    if ticket
      render json: Support::TicketSerializer.new(ticket).as_json
    else
      last_ticket = current_jwt_user.support_tickets.order(created_at: :desc).first
      render json: { ticket: last_ticket ? Support::TicketSerializer.new(last_ticket).as_json : nil }
    end
  end

  # POST /support/ticket
  def create
    ticket = Support::TicketCreator.new(
      user: current_jwt_user,
      subject: params[:subject],
      initial_body: params[:body],
      match_id: params[:match_id]
    ).call

    ActionCable.server.broadcast(
      "support_admin",
      { type: "new_ticket", ticket: Support::TicketSummarySerializer.new(ticket).as_json }
    )

    render json: Support::TicketSerializer.new(ticket).as_json, status: :created
  end

  # POST /support/ticket/close
  def close
    @ticket.close!
    broadcast_status_update
    render json: { status: @ticket.status }
  rescue AASM::InvalidTransition
    render json: { error: "Ticket cannot be closed from its current state" }, status: :unprocessable_entity
  end

  # POST /support/ticket/reopen
  def reopen
    @ticket.reopen!
    broadcast_status_update
    render json: { status: @ticket.status }
  rescue AASM::InvalidTransition
    render json: { error: "Ticket cannot be reopened from its current state" }, status: :unprocessable_entity
  end

  private

  def set_ticket
    ticket_id = params[:id].presence || current_jwt_user.support_tickets.active.pick(:id)
    @ticket = current_jwt_user.support_tickets.find(ticket_id)
  end

  def broadcast_status_update
    ActionCable.server.broadcast(
      "support_ticket_#{@ticket.id}",
      { type: "status_change", status: @ticket.status }
    )
    ActionCable.server.broadcast(
      "support_admin",
      { type: "status_change", ticket: Support::TicketSummarySerializer.new(@ticket.reload).as_json }
    )
  end
end
