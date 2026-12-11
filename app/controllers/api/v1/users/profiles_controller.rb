# frozen_string_literal: true

module Api
  module V1
    module Users
      # Lets an authenticated staff user view their own profile, set their own
      # name and choose their working campaign.
      class ProfilesController < ProtectedStaffController
        # Returns the current staff user's own profile details.
        def show
          authorize current_user, :show?
          render_success(data: ::Users::ProfileSerializer.new(current_user).as_json)
        end

        # Sets the staff member's own `name` and/or working campaign (`selected_campaign_id`: a campaign id, or null
        # for all campaigns -- every candidate list, dashboard and report follows it). Only the keys sent change.
        def update
          authorize current_user, :update_profile?

          ::Users::ProfileUpdateService.call(user: current_user, attributes: profile_attributes,
                                             request_id: request.request_id)
          render_success(data: ::Users::ProfileSerializer.new(current_user).as_json)
        end

        private

        def profile_params
          @profile_params ||= params.expect(profile: %i[name selected_campaign_id])
        end

        def profile_attributes
          attributes = {}
          attributes[:name] = profile_params[:name].to_s if profile_params.key?(:name)
          attributes[:selected_campaign] = selected_campaign if profile_params.key?(:selected_campaign_id)
          attributes
        end

        def selected_campaign
          campaign_id = profile_params[:selected_campaign_id].presence
          return if campaign_id.nil?

          data_scope.campaigns(::Campaign.active).find_by(public_id: campaign_id) ||
            raise(ValidationError.new(field: 'profile.selected_campaign_id',
                                      message: I18n.t('api.errors.unknown_campaign')))
        end
      end
    end
  end
end
