# frozen_string_literal: true

# == Schema Information
#
# Table name: support_tickets
#
#  id         :bigint           not null, primary key
#  subject    :string           not null
#  status     :string           default("open"), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#  match_id   :bigint
#

class Support::Ticket < ApplicationRecord
  include AASM

  self.table_name = "support_tickets"

  belongs_to :user
  belongs_to :match, optional: true
  has_many :messages, class_name: "Support::Message",
                      foreign_key: :support_ticket_id,
                      dependent: :destroy,
                      inverse_of: :ticket

  validates :subject, presence: true, length: { maximum: 255 }

  aasm column: :status do
    state :open, initial: true
    state :in_progress
    state :resolved
    state :closed

    event :start do
      transitions from: :open, to: :in_progress
    end

    event :resolve do
      transitions from: [ :open, :in_progress ], to: :resolved
    end

    event :close do
      transitions from: [ :open, :in_progress, :resolved ], to: :closed
    end

    event :reopen do
      transitions from: [ :resolved, :closed ], to: :open
    end
  end

  scope :active, -> { where(status: %w[open in_progress]) }
  scope :for_admin, -> { includes(:user, :messages).order(updated_at: :desc) }

  def accepting_messages?
    open? || in_progress?
  end
end
