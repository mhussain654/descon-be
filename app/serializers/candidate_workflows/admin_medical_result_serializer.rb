# frozen_string_literal: true

module CandidateWorkflows
  # Staff view of one medical result (includes who recorded it: role and name).
  class AdminMedicalResultSerializer
    def initialize(result)
      @result = result
    end

    def as_json(*)
      MedicalResultSerializer.new(@result).as_json.merge(
        note: @result.note,
        recorded_by: ::Users::ActorReference.call(@result.recorded_by)
      )
    end
  end
end
