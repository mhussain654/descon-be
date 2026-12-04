# frozen_string_literal: true

module Admin
  module Exports
    # The Authentication page's Candidates tab as CSV: who, their number and CNIC,
    # when they last signed in and used the app, and how often.
    class CandidateSignInsCsv < ListCsv
      COLUMNS = %i[name mobile_number cnic last_sign_in last_used_app sign_ins otps_sent].freeze

      private

      # The list's own query again for one batch, which carries the counts and times.
      def rows_for(ids)
        query = ::Admin::AuthenticationLogs::CandidateIndexQuery.new(scope: ::Candidate.where(id: ids), params: {})
        in_order_of(query.sorted_scope.to_a, ids)
      end

      def cells(row)
        [row.full_name, local_mobile_number(row.mobile_number), row.cnic,
         local_time(row.last_login_at), local_time(row.last_seen_at), row.login_count, row.otp_count]
      end
    end
  end
end
