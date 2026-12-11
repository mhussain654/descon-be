# frozen_string_literal: true

require 'rails_helper'
require 'rake'

RSpec.describe 'db:seed rake task' do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
  end

  before do
    Rake::Task['db:seed'].reenable
  end

  it 'runs cleanly against the current (fresh, migrated, empty) database' do
    expect { Rake::Task['db:seed'].invoke }.not_to raise_error
  end

  it 'is idempotent -- running it again does not raise or create duplicates' do
    Rake::Task['db:seed'].invoke
    Rake::Task['db:seed'].reenable
    counts_before = %w[Country Project Craft DocumentType Role Permission WorkflowStage Candidate]
                    .map { |name| name.constantize.count }

    expect { Rake::Task['db:seed'].invoke }.not_to raise_error

    counts_after = %w[Country Project Craft DocumentType Role Permission WorkflowStage Candidate]
                   .map { |name| name.constantize.count }
    expect(counts_after).to eq(counts_before)
  end

  context 'when the store reviewer credentials are set' do
    before do
      allow(StoreReview::Account).to receive(:setting).with(:cnic).and_return('12345-6789012-3')
      allow(StoreReview::Account).to receive(:setting).with(:otp_code).and_return('246810')
    end

    it 'creates the reviewer candidate at Enrolled once a staff administrator exists' do
      admin = create(:user, role: 'super_user')

      2.times do
        Rake::Task['db:seed'].reenable
        Rake::Task['db:seed'].invoke
      end

      reviewers = Candidate.where(cnic: '12345-6789012-3')
      expect(reviewers.count).to eq(1)
      expect(reviewers.first).to have_attributes(created_by: admin, status_code: 'registered')
      expect(reviewers.first.current_assignment.campaign).to eq(Campaign.test_campaign)
      expect(Campaign.test_campaign).to have_attributes(code: 'TEST', kind: 'test')
    end

    it 'records a developer as the creator when no administrator is left (after the pre-launch cleanup)' do
      developer = create(:user, role: 'developer')

      Rake::Task['db:seed'].invoke

      expect(Candidate.find_by!(cnic: '12345-6789012-3').created_by).to eq(developer)
    end

    it 'skips the reviewer candidate while there is no staff administrator' do
      Rake::Task['db:seed'].invoke

      expect(Candidate.where(cnic: '12345-6789012-3')).not_to exist
    end
  end

  it 'seeds the roles, permissions and canonical workflow stages required by MPS-106' do
    Rake::Task['db:seed'].invoke

    expect(Role.pluck(:code)).to match_array(Role::SYSTEM_ROLES.map { |r| r.fetch(:code) })
    expect(WorkflowStage.count).to eq(30)
    expect(WorkflowStage.pluck(:code)).to match_array(WorkflowStage::CANONICAL_STAGES.map { |s| s.fetch(:code) })
  end

  it 'seeds a default, inactive, bilingual AI call script only for the plausible stages (MPS-708)' do
    Rake::Task['db:seed'].invoke

    expected_stages = WorkflowStage::CANONICAL_STAGES.map { |stage| stage.fetch(:code) }
    expect(WorkflowStageCallScript.pluck(:workflow_stage_code)).to match_array(expected_stages)
    expect(WorkflowStageCallScript.distinct.pluck(:active)).to eq([false])
    # Only the stages of the approved starter voices have a voice, and they are still switched off.
    starter = AiCalls::InstallStarterRobocallVoicesService::STARTER_VOICES
    expect(WorkflowStageCallScript.where.not(voice_id: nil).pluck(:workflow_stage_code, :voice_id))
      .to match_array(starter.map { |entry| [entry.fetch(:stage_code), entry.fetch(:voice_id)] })
    expect(RobocallVoice.pluck(:voice_id)).to match_array(starter.pluck(:voice_id))
    with_wording = %w[verified fee_paid qvc_completed_outcome_received visa_issued_or_rejected
                      appeared_for_protection mobilized]
    expect(WorkflowStageCallScript.where(workflow_stage_code: with_wording).pluck(:announcement_en)).to all(be_present)
    expect(WorkflowStageCallScript.where(workflow_stage_code: with_wording).pluck(:announcement_ur)).to all(be_present)
  end

  it 'does not clobber an admin-edited AI call script on a second seed run' do
    Rake::Task['db:seed'].invoke
    WorkflowStageCallScript.find_by!(workflow_stage_code: 'verified').update!(
      announcement_en: 'Approved wording.', active: true
    )
    Rake::Task['db:seed'].reenable

    Rake::Task['db:seed'].invoke

    script = WorkflowStageCallScript.find_by!(workflow_stage_code: 'verified')
    expect(script.announcement_en).to eq('Approved wording.')
    expect(script.active).to be(true)
  end

  it 'publishes the finalized KSA, Qatar, UAE and Oman processes and the common one once, for all seven countries' do
    Rake::Task['db:seed'].invoke

    expect(Country.pluck(:code)).to include('uae', 'saudi_arabia', 'qatar', 'oman', 'kuwait', 'azerbaijan',
                                            'south_africa')
    expect(MobilizationProcess.active.pluck(:code, :version)).to contain_exactly(
      ['common_mobilization', 3], ['ksa_mobilization', 3], ['qatar_mobilization', 2], ['uae_mobilization', 2],
      ['oman_mobilization', 2]
    )
    expect(MobilizationProcess.resolve_for(Country.find_by!(code: 'oman')).code).to eq('oman_mobilization')
    expect(MobilizationProcess.resolve_for(Country.find_by!(code: 'kuwait')).code).to eq('common_mobilization')

    Rake::Task['db:seed'].reenable
    expect { Rake::Task['db:seed'].invoke }.not_to change(MobilizationProcessStage, :count)
  end

  it 'seeds reference catalogs: countries, projects, crafts and document types' do
    Rake::Task['db:seed'].invoke

    expect(Country.count).to be_positive
    expect(Project.count).to be_positive
    expect(Craft.count).to be_positive
    expect(DocumentType.where(active: true).pluck(:code)).to include('passport', 'cnic', 'next_of_kin_cnic', 'cv')
  end

  it 'does not seed the demo candidates (or their supporting user) in the test environment' do
    # db:prepare runs this file for real -- not inside a rolled-back RSpec
    # transaction -- against a freshly created database (e.g. in CI). The
    # demo candidates exist for manual/frontend exploratory testing against
    # a real running server, not as automated-test fixtures; seeding them
    # here would leave a real, persisted User + Candidate rows that
    # pre-existing specs (e.g. Idempotency::RequestHandler's `User.
    # delete_all` cleanup, the users index pagination spec) never accounted
    # for. This regression-tests the fix, not just the feature.
    Rake::Task['db:seed'].invoke

    expect(Candidate.count).to eq(0)
    expect(User.find_by(email: 'seed-data@descon.local')).to be_nil
  end

  it 'does not seed the reserved demo candidates by default outside development' do
    allow(Rails.env).to receive_messages(test?: false, development?: false)

    Rake::Task['db:seed'].invoke

    expect(Candidate.find_by(cnic: '11111-1111111-1')).to be_nil
    expect(Candidate.find_by(cnic: '22222-2222222-2')).to be_nil
    expect(User.find_by(email: 'seed-data@descon.local')).to be_nil
  end

  it 'seeds the reserved demo candidates only in development with explicit opt-in' do
    allow(Rails.env).to receive(:development?).and_return(true)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('SEED_DEMO_DATA', 'false').and_return('true')

    Rake::Task['db:seed'].invoke

    valid = Candidate.find_by(cnic: '11111-1111111-1')
    undeliverable = Candidate.find_by(cnic: '22222-2222222-2')

    expect(valid).to be_present
    expect(valid.mobile_number).to eq('+923001234567')
    expect(undeliverable).to be_present
    expect(undeliverable.mobile_number).to eq('+920000000000')
    expect(Candidate.find_by(cnic: '99999-9999999-9')).to be_nil
  end
end
