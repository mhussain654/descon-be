# frozen_string_literal: true

def qa_seed_stage_count(candidates) = candidates.map { |c| c.fetch(:profile).stage }.uniq.size

def print_qa_seed_counts(candidates)
  puts "  #{candidates.size} candidates across #{qa_seed_stage_count(candidates)} workflow stages"
  puts "  #{candidates.count { |c| c.fetch(:profile).ai_call }} AI calls"
  puts "  #{Payment.count} payments, #{CandidateVisaDecision.count} visa decisions, " \
       "#{CandidateQvcAttempt.count} QVC attempts, #{CandidateProtectionRecord.count} protection records, " \
       "#{CandidateFlightDetail.count} flight details"
  puts "  #{AuditEvent.count} audit events, #{Communication.count} communications"
end

def print_qa_seed_login_hint
  puts "\nLog in as any seeded staff user with password '#{DevData::QaDataSeeder::PASSWORD}', e.g.:"
  DevData::QaDataSeeder::PERSONA_ROLES.each_key { |persona| puts "  qa-#{persona}1@descon.local" }
end

def print_qa_seed_summary(candidates)
  puts "\nDone. Created:"
  print_qa_seed_counts(candidates)
  print_qa_seed_login_hint
end

def run_qa_seed_task
  require Rails.root.join('lib/dev_data/qa_data_seeder')
  puts "Seeding #{DevData::QaDataSeeder::PROFILES.size} QA candidates across every workflow stage..."
  print_qa_seed_summary(DevData::QaDataSeeder.call)
rescue RuntimeError => e
  abort(e.message)
end

def run_qa_clear_task
  require Rails.root.join('lib/dev_data/qa_data_clearer')
  cleared_count = DevData::QaDataClearer.call
  cleared_count.zero? ? puts('No QA seed data found.') : puts("Cleared QA seed data (#{cleared_count} candidates).")
rescue RuntimeError => e
  abort(e.message)
end

namespace :dev_data do
  desc 'Gives a candidate at the fee stage the login code 123456 for one hour, to try the payment screen ' \
       'locally: bin/rails "dev_data:payment_test_candidate[3210225612443]" (without a CNIC, any candidate who ' \
       'can pay is used and printed). Development-only.'
  task :payment_test_candidate, [:cnic] => :environment do |_task, args|
    require Rails.root.join('lib/dev_data/payment_test_candidate')
    candidate = DevData::PaymentTestCandidate.call(cnic: args[:cnic])
    number = candidate.current_assignment.registration_number || 'not set'
    puts "Candidate: #{candidate.full_name} (registration number #{number})"
    puts "CNIC:      #{candidate.cnic}"
    puts "Login code: #{DevData::PaymentTestCandidate::CODE} (valid 1 hour)."
    puts 'In the app, enter the CNIC and request the code within a minute of running this, then type the code.'
  rescue RuntimeError => e
    abort(e.message)
  end

  desc 'Seeds ~25 candidates spread across every workflow stage, plus documents, QVC/visa/' \
       'protection/flight/payment records, AI calls, communications, audit events, document ' \
       'submissions, an import batch, and database backups -- enough to manually exercise every ' \
       'admin tab and filter combination. Development-only; refuses to run elsewhere.'
  task seed_qa_data: :environment do
    run_qa_seed_task
  end

  desc 'Removes everything dev_data:seed_qa_data created. Development-only.'
  task clear_qa_data: :environment do
    run_qa_clear_task
  end
end
