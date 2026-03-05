# frozen_string_literal: true

class Support::MessageSerializer < BaseSerializer
  def as_json
    {
      id: @record.id,
      body: @record.body,
      from_admin: @record.from_admin?,
      sender: sender_name,
      created_at: @record.created_at.iso8601
    }
  end

  private

  def sender_name
    @record.from_admin? ? "Support" : @record.sender&.display_name
  end
end
