# frozen_string_literal: true

module Users
  class ProfileSerializer
    def initialize(user)
      @user = user
    end

    def as_json(*)
      {
        id: @user.public_id,
        name: @user.name,
        email: @user.email,
        role: @user.role,
        permissions: @user.effective_permission_codes,
        # Whether documents need an approver's final decision (App Settings switch).
        document_approval_enabled: ::AppFeatureSetting.enabled?(:document_approval),
        photo_url: ::Users::ProfilePhotos::UrlBuilder.call(user: @user),
        selected_campaign:
      }
    end

    private

    # The working campaign, with the stages of its country's process
    # (`stage_codes`, in order; nil for a campaign with no country) so every
    # stage list and filter shows only those.
    def selected_campaign
      campaign = @user.selected_campaign
      return if campaign.nil?

      stage_codes = campaign.country && ::MobilizationProcess.stage_codes_for(campaign.country)
      ::Admin::CampaignSerializer.new(campaign).as_json.merge(stage_codes:)
    end
  end
end
