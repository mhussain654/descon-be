# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::FromStages do
  it 'offers each stage that comes straight before one moved in bulk, in catalog order' do
    codes = described_class.call.pluck(:code)

    expect(codes).to include('verified', 'medical_appointment', 'documents_shared_with_qatar_bu',
                             'flight_details_uploaded')
    expect(codes).not_to include('fee_pending', 'qvc_completed_outcome_received', 'mobilized', 'campaign_nomination')
    positions = WorkflowStage.where(code: codes).index_by(&:code).values_at(*codes).map(&:position)
    expect(positions).to eq(positions.sort)
  end

  it "offers only the stages of the given country's process" do
    codes = described_class.call(country: process_country(:saudi_arabia)).pluck(:code)

    expect(codes).to include('verified', 'gamca_medical_pending', 'e_number_received')
    expect(codes).not_to include('medical_appointment', 'documents_shared_with_qatar_bu', 'qvc_appointment_booked')
  end
end
