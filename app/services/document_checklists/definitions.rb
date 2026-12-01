# frozen_string_literal: true

module DocumentChecklists
  # The approved document catalog and per-country checklists, reviewed
  # through PRs rather than built in an admin UI (first release). The common
  # checklist applies to every country; KSA and Qatar add their confirmed
  # documents. The five provisional countries (UAE, Oman, Kuwait, Azerbaijan,
  # South Africa) get the common checklist only.
  module Definitions
    # Every document can be one scanned PDF or photos (JPEG or PNG). A photo
    # must be at least Candidates::Documents::ImageDimensions::MINIMUM_SIDE
    # pixels on both sides, so it stays readable for the visa application.
    CONTENT_TYPES = %w[application/pdf image/jpeg image/png].freeze

    # How each kind of document is uploaded. A two-page or two-sided document
    # (passport, CNIC, next of kin's CNIC, driving licence) is one PDF holding
    # both pages/sides, or a photo of each page/side.
    UPLOAD_PROFILES = {
      single: { minimum_files: 1, maximum_files: 1, combined_pdf_allowed: false, allowed_side_codes: [] },
      photo: { minimum_files: 1, maximum_files: 1, combined_pdf_allowed: false, allowed_side_codes: [] },
      two_pages: { minimum_files: 1, maximum_files: 2, combined_pdf_allowed: true,
                   allowed_side_codes: %w[combined page_1 page_2] },
      two_sided: { minimum_files: 1, maximum_files: 2, combined_pdf_allowed: true,
                   allowed_side_codes: %w[combined front back] },
      certificates: { minimum_files: 1, maximum_files: 10, combined_pdf_allowed: false,
                      allowed_side_codes: %w[certificate] }
    }.freeze

    DOCUMENT_TYPES = [
      { code: 'passport', name_en: 'Passport', name_ur: 'پاسپورٹ', requires_number: true, requires_expiry: true },
      { code: 'cnic', name_en: 'CNIC', name_ur: 'شناختی کارڈ', requires_expiry: true },
      { code: 'photograph', name_en: 'Photograph (Blue Background)', name_ur: 'تصویر (نیلا پس منظر)' },
      { code: 'next_of_kin_cnic', name_en: 'Next of Kin CNIC', name_ur: 'قریبی رشتہ دار (نیکسٹ آف کن) کا شناختی کارڈ',
        requires_expiry: true },
      { code: 'marriage_certificate', name_en: 'Marriage Certificate', name_ur: 'نکاح نامہ' },
      { code: 'cv', name_en: 'CV / Resume', name_ur: 'سی وی / ریزیومے' },
      { code: 'educational_certificates', name_en: 'Educational Certificates', name_ur: 'تعلیمی اسناد' },
      { code: 'experience_certificates', name_en: 'Experience Certificates', name_ur: 'تجربے کے سرٹیفکیٹس' },
      { code: 'gamca_medical_report', name_en: 'GAMCA / Wafid Medical Report',
        name_ur: 'GAMCA / وافد میڈیکل رپورٹ' },
      { code: 'police_character', name_en: 'Police Character Certificate', name_ur: 'پولیس کریکٹر سرٹیفکیٹ',
        requires_expiry: true },
      { code: 'polio_certificate', name_en: 'Polio Certificate / Card', name_ur: 'پولیو سرٹیفکیٹ / کارڈ' },
      { code: 'qatar_driving_licence', name_en: 'Qatar Driving Licence', name_ur: 'قطر ڈرائیونگ لائسنس',
        requires_expiry: true }
    ].freeze

    # Superseded codes: kept (inactive) because existing documents may
    # reference them, never offered again. The cheque copy is retired because
    # the Bank Account Details form already takes a cheque as its proof.
    RETIRED_DOCUMENT_TYPE_CODES = %w[cnic_front cnic_back experience_letter certificates cheque_image
                                     bank_details cheque_copy].freeze

    # [document code, upload profile, extra attributes] in display order.
    # The marriage certificate is asked for only when the next of kin is the
    # candidate's wife (RequirementResolver), straight after the next of kin's CNIC.
    COMMON = [
      ['passport', :two_pages], ['cnic', :two_sided], ['photograph', :photo], ['next_of_kin_cnic', :two_sided],
      ['marriage_certificate', :single, { next_of_kin_spouse_only: true }],
      ['cv', :single], ['educational_certificates', :certificates], ['experience_certificates', :certificates]
    ].freeze

    COUNTRY_ADDITIONS = {
      # Optional: the medical is booked after nomination. A candidate who already has
      # a report may upload it, and once approved the medical stages are passed
      # (CandidateWorkflows::GamcaReportMedicalPass).
      'saudi_arabia' => [['gamca_medical_report', :single, { requirement_level: 'optional' }]],
      'qatar' => [
        ['police_character', :single], ['polio_certificate', :single],
        ['qatar_driving_licence', :two_sided, { driver_only: true }]
      ]
    }.freeze

    module_function

    # Every requirement row: { document_code:, country_code:, attributes: }.
    def requirements
      rows = COMMON.each_with_index.map { |entry, index| requirement_row(entry, nil, index + 1) }
      COUNTRY_ADDITIONS.each do |country_code, entries|
        entries.each_with_index do |entry, index|
          rows << requirement_row(entry, country_code, COMMON.size + index + 1)
        end
      end
      rows
    end

    def requirement_row((document_code, profile, extra), country_code, display_position)
      instructions_en, instructions_ur = Instructions::TEXT.fetch(document_code)
      attributes = { accepted_content_types: CONTENT_TYPES }.merge(UPLOAD_PROFILES.fetch(profile)).merge(
        requirement_level: 'required', display_position:, instructions_en:, instructions_ur:,
        driver_only: false, next_of_kin_spouse_only: false, active: true
      ).merge(extra || {})
      { document_code:, country_code:, attributes: }
    end
  end
end
