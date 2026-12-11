# frozen_string_literal: true

module Api
  module V1
    module Admin
      # The Bulk stage update page's list (Admin::BulkStageUpdates::CandidateQuery),
      # in the working campaign:
      # - no `stage_code`: just `meta.from_stages`, the stages to pick from (the
      #   working campaign's country's, or every country's under all campaigns);
      # - `stage_code`: also `meta.next_stages`, how many candidates there go to
      #   each next stage;
      # - with `to_stage_code` too: one page of those candidates (100 by
      #   default, movable first, then by name), the totals and the form for
      #   the next stage with its defaults.
      class BulkStageUpdateCandidatesController < ProtectedStaffController
        include PageParameters

        PAGE_SIZE = BulkStageUpdate::MAX_CANDIDATES

        def index
          authorize ::BulkStageUpdate, :candidates?, policy_class: ::Admin::BulkStageUpdatePolicy
          scope = campaign_selection.apply(policy_scope(::Candidate,
                                                        policy_scope_class: ::Admin::CandidateWorkflowPolicy::Scope))
          return render_from_stages if stage_code.blank?

          validate_codes!
          query = candidate_query(scope)
          to_stage_code.present? ? render_page(query) : render_next_stages(query)
        end

        private

        def candidate_query(scope)
          ::Admin::BulkStageUpdates::CandidateQuery.new(
            scope:, stage_code:, to_stage_code:, craft_code: params.dig(:filter, :craft_code), search: params[:search]
          )
        end

        def stage_code = params[:stage_code].to_s.strip.downcase.presence

        def to_stage_code = params[:to_stage_code].to_s.strip.downcase.presence

        def validate_codes!
          raise InvalidQueryParameterError.new(field: 'stage_code') unless ::WorkflowStage.exists?(code: stage_code)
          return if to_stage_code.nil? || ::Admin::BulkStageUpdates::Stages.allowed_stage_code?(to_stage_code)

          raise InvalidQueryParameterError.new(field: 'to_stage_code')
        end

        def render_from_stages
          from_stages = ::Admin::BulkStageUpdates::FromStages.call(country: campaign_selection.country)
          render_collection(data: [], pagination: pagination(1, PAGE_SIZE, 0), meta: { from_stages: })
        end

        def render_next_stages(query)
          render_collection(data: [], pagination: pagination(1, PAGE_SIZE, 0),
                            meta: { from_stage: stage_json(stage_code), next_stages: next_stages(query) })
        end

        def render_page(query)
          page = page_param(:number) || 1
          size = page_param(:size) || PAGE_SIZE
          raise InvalidQueryParameterError.new(field: 'page.size') if size > PAGE_SIZE

          total = query.scope.count
          render_collection(data: rows(query.page(offset: (page - 1) * size, limit: size)),
                            pagination: pagination(page, size, total), meta: page_meta(query, total))
        end

        def page_meta(query, total)
          held = query.held_count
          {
            from_stage: stage_json(stage_code), next_stages: next_stages(query), to_stage: stage_json(to_stage_code),
            totals: { candidate_count: total, movable_count: total - held, held_count: held },
            form: { fields: ::Admin::BulkStageUpdates::Stages.fields_for(to_stage_code) },
            limits: { max_candidates: BulkStageUpdate::MAX_CANDIDATES }
          }
        end

        def rows(candidates)
          fees = ::Payments::FeeResolver.amounts_by_assignment(candidates.map(&:current_assignment))
          candidates.map { |candidate| ::Admin::BulkStageUpdates::CandidateSerializer.new(candidate, fees:).as_json }
        end

        def next_stages(query)
          counts = query.next_stage_counts
          ::WorkflowStage.where(code: counts.keys).order(:position).map do |stage|
            { code: stage.code, name: ::Admin::BulkStageUpdates::Stages.stage_name(stage),
              action_type: ::MobilizationProcesses::Definitions.action_type_for(stage.code),
              count: counts.fetch(stage.code) }
          end
        end

        def stage_json(code)
          stage = ::WorkflowStage.find_by!(code:)
          { code: stage.code, name: ::Admin::BulkStageUpdates::Stages.stage_name(stage) }
        end
      end
    end
  end
end
