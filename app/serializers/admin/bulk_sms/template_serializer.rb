# frozen_string_literal: true

module Admin
  module BulkSms
    # One message a bulk SMS can send: its code, its own name (a developer-added
    # one; built-in ones are named by the app), the languages it has a template
    # for and the values the system fills in (name, country).
    class TemplateSerializer
      def initialize(template)
        @template = template
      end

      def as_json(*)
        {
          message_code: @template.message_code,
          name: @template.custom_name,
          locales: CandidateSmsDelivery::LOCALES.select { |locale| @template.template_id_for(locale).present? },
          variables: @template.variables
        }
      end
    end
  end
end
