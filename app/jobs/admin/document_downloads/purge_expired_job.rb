# frozen_string_literal: true

module Admin
  module DocumentDownloads
    class PurgeExpiredJob < ApplicationJob
      queue_as :default

      def perform
        ::Admin::DocumentDownloads::PurgeExpiredService.call
      end
    end
  end
end
