# frozen_string_literal: true

class DocumentAlreadyCheckedError < BaseError
  def initialize(message: nil)
    message ||= I18n.t('api.errors.document_already_checked')
    super(code: 'document_already_checked', message:, status: :unprocessable_content)
  end
end
