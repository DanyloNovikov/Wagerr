# frozen_string_literal: true

class SupportTicketChannel < ApplicationCable::Channel
  RATE_LIMIT_MAX = 10
  RATE_LIMIT_WINDOW = 60

  def subscribed
    @ticket = Support::Ticket.active.find_by(user: current_user)
    return reject unless @ticket

    stream_from "support_ticket_#{@ticket.id}"
  end

  def send_message(data)
    return transmit({ error: "No active ticket" }) unless @ticket
    return transmit({ error: "Ticket is closed" }) unless @ticket.reload.accepting_messages?

    body = data["body"].to_s.strip
    return transmit({ error: "Message cannot be blank" }) if body.blank?
    return transmit({ error: "Message too long" }) if body.length > 4000
    return transmit({ error: "Rate limit exceeded" }) if rate_limited?

    message = Support::MessageCreator.new(
      ticket: @ticket,
      sender: current_user,
      body: body
    ).call

    ActionCable.server.broadcast(
      "support_ticket_#{@ticket.id}",
      Support::MessageSerializer.new(message).as_json
    )

    ActionCable.server.broadcast(
      "support_admin",
      { type: "new_message", ticket: Support::TicketSummarySerializer.new(@ticket.reload).as_json }
    )
  rescue Support::MessageCreator::TicketClosedError
    transmit({ error: "Ticket is closed" })
  end

  private

  def rate_limited?
    key = "support_rate:#{current_user.id}"
    # Seed the counter only on the first message in this window, anchoring the TTL.
    # write with unless_exist: true is atomic — it will not extend the window on subsequent messages.
    Rails.cache.write(key, 0, expires_in: RATE_LIMIT_WINDOW.seconds, unless_exist: true)
    # increment is atomic and returns the new value.
    count = Rails.cache.increment(key)
    count > RATE_LIMIT_MAX
  end
end
