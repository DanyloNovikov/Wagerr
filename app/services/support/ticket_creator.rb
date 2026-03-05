# frozen_string_literal: true

class Support::TicketCreator
  def initialize(user:, subject:, initial_body:, match_id: nil)
    @user = user
    @subject = subject
    @initial_body = initial_body
    @match_id = match_id
  end

  def call
    Support::TicketCreationValidator.new.validate!(
      user: @user,
      subject: @subject,
      initial_body: @initial_body,
      match_id: @match_id
    )

    ActiveRecord::Base.transaction do
      ticket = Support::Ticket.create!(
        user: @user,
        subject: @subject.strip,
        match_id: @match_id.presence
      )

      Support::Message.create!(
        ticket: ticket,
        sender: @user,
        body: @initial_body.strip
      )

      ticket
    end
  end
end
