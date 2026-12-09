# frozen_string_literal: true

require 'rails_helper'
require 'rake'

RSpec.describe 'candidate_reset rake tasks' do
  before(:all) do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
  end

  before do
    ensure_staff_authorization_reference_data!
    Rake::Task['candidate_reset:preview'].reenable
    Rake::Task['candidate_reset:run'].reenable
  end

  it 'previews the counts and the confirm command without deleting anything' do
    create(:candidate)

    expect { Rake::Task['candidate_reset:preview'].invoke }
      .to output(%r{Kept: every staff account.*bin/rails candidate_reset:run CONFIRM=DELETE-ALL-CANDIDATES}m).to_stdout
    expect(Candidate.count).to be_positive
  end

  it 'refuses to run without the confirmation word' do
    create(:candidate)

    expect do
      Rake::Task['candidate_reset:run'].invoke
    end.to raise_error(SystemExit).and output(/DELETE-ALL-CANDIDATES/).to_stderr
    expect(Candidate.count).to be_positive
  end

  it 'runs with the confirmation word, keeps staff and reminds to seed' do
    staff = create(:user, role: 'super_user')
    create(:candidate)

    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('CONFIRM', nil).and_return('DELETE-ALL-CANDIDATES')

    expect { Rake::Task['candidate_reset:run'].invoke }.to output(%r{Now run: bin/rails db:seed}).to_stdout
    expect(Candidate.count).to eq(0)
    expect(User.exists?(staff.id)).to be(true)
  end
end
