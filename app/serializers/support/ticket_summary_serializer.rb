# frozen_string_literal: true

class Support::TicketSummarySerializer < BaseSerializer
  def as_json
    last_msg = last_message
    {
      id: @record.id,
      subject: @record.subject,
      status: @record.status,
      user_name: @record.user.display_name,
      user_id: @record.user_id,
      last_message_at: last_msg&.created_at&.iso8601,
      last_message: last_msg&.body&.truncate(80),
      updated_at: @record.updated_at.iso8601
    }
  end

  private

  def last_message
    if @record.association(:messages).loaded?
      @record.messages.max_by(&:created_at)
    else
      @record.messages.order(:created_at).last
    end
  end
end
