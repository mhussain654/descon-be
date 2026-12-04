# frozen_string_literal: true

module Admin
  module Exports
    # The Mobilization list as CSV, from the same row data the page shows.
    class MobilizationsCsv < ListCsv
      COLUMNS = %i[name file_number country project craft airline flight_number sector departure ticket
                   boarding_pass boarding_pass_uploaded_at mobilized_on status].freeze

      private

      def rows_for(ids)
        details = ::CandidateFlightDetail.where(id: ids)
                                         .includes(:ticket_attachment,
                                                   candidate_assignment: %i[candidate country project craft])
        in_order_of(details, ids).map { |detail| ::Admin::MobilizationSerializer.new(detail).as_json }
      end

      def cells(row)
        candidate_cells(row[:candidate]) + flight_cells(row) + progress_cells(row)
      end

      def candidate_cells(candidate)
        candidate.values_at(:full_name, :registration_number, :country_name, :project_name, :craft_name)
      end

      def flight_cells(row)
        row.values_at(:airline, :flight_number, :sector) + [local_time(row[:flight_departure_at])]
      end

      def progress_cells(row)
        [
          label(:ticket, row[:ticket_attached] ? 'attached' : 'missing'),
          label(:boarding_pass, boarding_pass_state(row)),
          local_time(row[:boarding_pass_uploaded_at]),
          local_date(row[:mobilized_on]),
          label(:departure_status, row[:status])
        ]
      end

      def boarding_pass_state(row)
        return 'rejected' if row[:boarding_pass_rejected]

        row[:boarding_pass_uploaded_at] ? 'uploaded' : 'missing'
      end
    end
  end
end
