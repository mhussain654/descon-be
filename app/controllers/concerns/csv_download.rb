# frozen_string_literal: true

# Sends a staff CSV export and records it. The file holds personal details of
# many candidates, so every download is an audit event: who, how many rows and
# which filters were used -- never the filter values, as a search can be a CNIC
# or a mobile number.
module CsvDownload
  extend ActiveSupport::Concern

  private

  def send_audited_csv(export, name:, action_code:, applied_filters:, count_key: :row_count)
    record_export_audit!(action_code, { count_key => export.row_count }, applied_filters)
    response.set_header('Cache-Control', 'private, no-store')
    send_data export.content, filename: "#{name}-#{Time.zone.today.iso8601}.csv",
                              type: 'text/csv; charset=utf-8', disposition: 'attachment'
  end

  def record_export_audit!(action_code, counts, applied_filters)
    filter_codes = applied_filters.keys.map(&:to_s)
    filter_codes |= ['search'] if params[:search].to_s.strip.present?

    ::AuditEvent.create!(
      actor: current_user, entity_type: 'User', entity_id: current_user.id,
      action_code:, request_id: request.request_id, occurred_at: Time.current,
      metadata: counts.merge(filter_codes:)
    )
  end
end
