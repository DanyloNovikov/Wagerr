# frozen_string_literal: true

class Support::TicketSerializer < BaseSerializer
  def as_json
    {
      id: @record.id,
      subject: @record.subject,
      status: @record.status,
      match_id: @record.match_id,
      created_at: @record.created_at.iso8601,
      updated_at: @record.updated_at.iso8601,
      messages: Support::MessageSerializer.many(ordered_messages)
    }
  end

  private

  def ordered_messages
    if @record.association(:messages).loaded?
      @record.messages.sort_by(&:created_at)
    else
      @record.messages.order(:created_at)
    end
  end
end
