# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Admin::BulkStageUpdates::Stages do
  before { travel_to(Time.zone.parse('2026-12-11 08:00')) }

  it 'moves into the medical, QVC, KSA, protection, ticket and mobilized stages, never a visa decision or flight' do
    expect(described_class.stage_codes).to include('medical_pending', 'gamca_medical_completed',
                                                   'qvc_appointment_booked',
                                                   'e_number_requested', 'ticket_handover', 'mobilized')
    expect(described_class.stage_codes).not_to include('visa_issued_or_rejected', 'e_number_received',
                                                       'flight_details_uploaded', 'fee_paid')
  end

  it 'starts a medical result at Fit today, offering Fit and Unfit only' do
    expect(described_class.fields_for('medical_fit')).to eq([
                                                              { name: 'medical_outcome_code', type: 'enum',
                                                                required: true, values: %w[fit unfit], default: 'fit' },
                                                              { name: 'medical_result_date', type: 'iso_date',
                                                                required: true, default: '2026-12-11' }
                                                            ])
  end

  it 'fills a medical appointment and a QVC appointment from their settings' do
    MedicalAppointmentSetting.current.update!(center_name: 'Al-Shifa', appointment_time: '09:00')
    QvcAppointmentSetting.current.update!(center_name: 'QVC Islamabad', appointment_time: '10:30')

    expect(described_class.defaults_for('medical_appointment'))
      .to eq('medical_center_name' => 'Al-Shifa', 'medical_appointment_time' => '09:00')
    expect(described_class.defaults_for('qvc_appointment_booked'))
      .to eq('qvc_center_name' => 'QVC Islamabad', 'qvc_appointment_time' => '10:30')
  end

  it 'leaves the per-candidate ticket reference out of the ticket handover form' do
    expect(described_class.field_names_for('ticket_handover')).to eq(%w[ticket_handed_over_on])
  end
end
