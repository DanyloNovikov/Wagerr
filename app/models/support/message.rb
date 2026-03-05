# frozen_string_literal: true

# == Schema Information
#
# Table name: support_messages
#
#  id                :bigint           not null, primary key
#  body              :text             not null
#  sender_type       :string           not null
#  sender_id         :bigint           not null
#  created_at        :datetime         not null
#  support_ticket_id :bigint           not null
#

class Support::Message < ApplicationRecord
  self.table_name = "support_messages"

  belongs_to :ticket, class_name: "Support::Ticket",
                      foreign_key: :support_ticket_id,
                      inverse_of: :messages
  belongs_to :sender, polymorphic: true

  validates :body, presence: true, length: { maximum: 4000 }

  before_update { raise ActiveRecord::ReadOnlyRecord }

  def from_admin?
    sender_type == "AdminUser"
  end

  def from_user?
    sender_type == "User"
  end
end
