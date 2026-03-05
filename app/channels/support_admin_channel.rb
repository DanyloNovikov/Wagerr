# frozen_string_literal: true

class SupportAdminChannel < ApplicationCable::Channel
  def subscribed
    return reject unless current_admin_user

    stream_from "support_admin"
  end

  def reply(data)
    return reject unless current_admin_user

    ticket = Support::Ticket.find_by(id: data["ticket_id"])
    return transmit({ error: "Ticket not found" }) unless ticket
    return transmit({ error: "Ticket is not accepting messages" }) unless ticket.accepting_messages?

    body = data["body"].to_s.strip
    return transmit({ error: "Body cannot be blank" }) if body.blank?
    return transmit({ error: "Body too long" }) if body.length > 4000

    message = Support::MessageCreator.new(
      ticket: ticket,
      sender: current_admin_user,
      body: body
    ).call

    ActionCable.server.broadcast(
      "support_ticket_#{ticket.id}",
      Support::MessageSerializer.new(message).as_json
    )

    ActionCable.server.broadcast(
      "support_admin",
      { type: "new_message", ticket: Support::TicketSummarySerializer.new(ticket.reload).as_json }
    )
  end
end
