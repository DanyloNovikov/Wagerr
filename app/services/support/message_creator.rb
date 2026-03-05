# frozen_string_literal: true

class Support::MessageCreator
  def initialize(ticket:, sender:, body:)
    @ticket = ticket
    @sender = sender
    @body = body
  end

  def call
    raise Support::MessageCreator::TicketClosedError unless @ticket.accepting_messages?

    ActiveRecord::Base.transaction do
      @ticket.start! if @ticket.open? && @sender.is_a?(AdminUser)

      message = Support::Message.create!(
        ticket: @ticket,
        sender: @sender,
        body: @body.strip
      )

      @ticket.touch
      message
    end
  end

  class TicketClosedError < StandardError; end
end
