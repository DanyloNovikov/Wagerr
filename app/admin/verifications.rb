# frozen_string_literal: true

ActiveAdmin.register Verification do
  menu priority: 6

  actions :index, :show

  controller do
    def scoped_collection
      super.includes(:match, :winner_user)
    end
  end

  scope :all
  scope("Pending") { |s| s.where(status: %w[pending processing]) }
  scope("Confirmed") { |s| s.where(status: "confirmed") }
  scope("Rejected") { |s| s.where(status: "rejected") }
  scope("Error") { |s| s.where(status: "error") }

  filter :status, as: :select, collection: %w[pending processing confirmed rejected error]
  filter :confidence_score
  filter :created_at

  index do
    id_column
    column(:match) { |v| link_to "Match ##{v.match_id}", admin_match_path(v.match_id) }
    column :status do |v|
      css_class = case v.status
      when "confirmed" then "ok"
      when "rejected", "error" then "error"
      else "warning"
      end
      status_tag v.status, class: css_class
    end
    column :winner_detected
    column :confidence_score
    column("Source") { |v| v.source }
    column :error_message
    column :created_at
    actions
  end

  show do
    attributes_table do
      row :id
      row(:match) { |v| link_to "Match ##{v.match_id}", admin_match_path(v.match) }
      row :status
      row :winner_detected
      row(:winner_user) { |v| v.winner_user ? link_to(v.winner_user.display_name, admin_user_path(v.winner_user)) : "N/A" }
      row :confidence_score
      row("Source") { |v| v.source }
      row :error_message
      row :raw_ai_response do |v|
        pre v.raw_ai_response
      end
      row :verified_at
    end
  end
end
