# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The Ready for approval list (Admin::DocumentApprovals::ReadyQuery), longest
      # waiting first. `pagination.total_count` is also the menu's number.
      class DocumentApprovalCandidatesController < ProtectedStaffController
        include DocumentApprovalScope
        include PageParameters

        DEFAULT_PAGE_SIZE = 20
        MAX_PAGE_SIZE = 100

        def index
          authorize ::DocumentApprovalBatch, :candidates?, policy_class: ::Admin::DocumentApprovalPolicy
          page = page_param(:number) || 1
          size = page_param(:size) || DEFAULT_PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > MAX_PAGE_SIZE

          query = ready_query(params)
          render_collection(data: rows(query, page, size), pagination: pagination(page, size, query.count))
        end

        private

        def rows(query, page, size)
          query.page(offset: (page - 1) * size, limit: size,
                     preloads: ::Admin::DocumentApprovals::ReadyQuery::LIST_PRELOADS)
               .map { |row| ::Admin::DocumentApprovals::CandidateSerializer.new(row).as_json }
        end
      end
    end
  end
end
