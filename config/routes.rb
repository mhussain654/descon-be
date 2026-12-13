# frozen_string_literal: true

Rails.application.routes.draw do
  devise_for :users, skip: :all
  get 'api-docs', to: redirect('/api-docs/index.html')
  get 'openapi/openapi.yaml', to: 'openapi#show'

  namespace :api do
    namespace :v1 do
      namespace :auth do
        post :login, to: 'sessions#create'
        post :refresh, to: 'sessions#refresh'
        delete :logout, to: 'sessions#destroy'
      end

      namespace :candidate do
        namespace :auth do
          post :refresh, to: 'sessions#refresh'
          delete :logout, to: 'sessions#destroy'
          namespace :otp do
            post :request, to: 'requests#create'
            post :verify, to: 'verifications#create'
          end
        end

        resource :consent, only: %i[show create], controller: :consents
        resource :bank_detail, path: 'bank_details', only: %i[show update], controller: :bank_details
        resources :documents, only: %i[index create] do
          resource :access, only: :create, controller: :document_accesses
        end
        resources :document_submissions, only: :create
        resource :payment, only: %i[show create], controller: :payments do
          resource :voucher, only: :create, controller: :payment_vouchers
        end
        resource :application_progress, only: :show, controller: :application_progress
        resource :profile, only: %i[show update] do
          resource :photo, only: %i[update destroy], controller: :profile_photos
        end
        resources :notifications, only: :index do
          resource :read, only: :create, controller: :notification_reads
        end
        resources :notification_reads, only: :create
        resource :push_device, only: :update
        resource :workflow_state, only: :show
        resource :workflow_history, only: :show
        resource :flight_detail, only: :show, controller: :flight_details do
          resource :ticket_access, only: :create, controller: :flight_detail_ticket_accesses
          resource :boarding_pass, only: :update, controller: :flight_detail_boarding_passes
          resource :boarding_pass_access, only: :create, controller: :flight_detail_boarding_pass_accesses
        end
        resources :visa_decisions, only: :index do
          resource :visa_copy_access, only: :create, controller: :visa_decision_visa_copy_accesses
        end
        resources :training_videos, only: :index
        resource :support_setting, only: :show
      end

      namespace :admin do
        resources :candidates, only: %i[index create show update] do
          get :export, on: :collection, to: 'candidate_exports#show'
          resource :bank_detail, path: 'bank_details', only: :show, controller: :candidate_bank_details do
            resource :proof_access,
                     only: :create,
                     controller: :candidate_bank_detail_proof_accesses
            resource :check, only: :create, controller: :candidate_bank_detail_checks
            resource :verification, only: :create, controller: :candidate_bank_detail_verifications
            resource :rejection, only: :create, controller: :candidate_bank_detail_rejections
          end
          resource :profile_photo, only: [] do
            resource :approval, only: :create, controller: :candidate_profile_photo_approvals
            resource :rejection, only: :create, controller: :candidate_profile_photo_rejections
          end
        end
        resources :countries, only: %i[index create update destroy], param: :code do
          post :retirement, on: :member
          post :restoration, on: :member
        end
        resources :projects, only: %i[index create update destroy], param: :code do
          post :retirement, on: :member
          post :restoration, on: :member
        end
        resources :crafts, only: %i[index create update destroy], param: :code do
          post :retirement, on: :member
          post :restoration, on: :member
        end
        resources :campaigns, only: %i[index create]
        resources :document_requirements, only: %i[index create update]
        resources :workflow_stages, only: %i[index update], param: :code
        resources :mobilization_processes, only: :index
        resources :candidate_imports, only: %i[index show create] do
          get :template, on: :collection, controller: :candidate_import_templates, action: :show
          post :preflight, on: :collection
          post :commit, on: :collection
          get :error_export, on: :member
          resource :retry, only: :create, controller: :candidate_import_retries
        end
        resources :document_submissions, only: %i[index show] do
          get :export, on: :collection, to: 'document_submission_exports#show'
        end
        resources :payments, only: %i[index show] do
          get :export, on: :collection, to: 'payment_exports#show'
          resources :corrections, only: :create, controller: 'payments/corrections'
        end
        resources :mobilizations, only: :index do
          get :export, on: :collection, to: 'mobilization_exports#show'
        end
        resources :candidates, only: [] do
          resource :fee, only: %i[show update], controller: :candidate_fees
          resource :manual_payment, only: :create, controller: :candidate_manual_payments
          resource :workflow_state, only: :show, controller: :candidate_workflow_states
          resource :workflow_history, only: :show, controller: :candidate_workflow_histories
          resources :workflow_transitions, only: %i[index create], controller: :candidate_workflow_transitions
          resources :qvc_attempts, only: %i[index create update], controller: :candidate_qvc_attempts
          resources :medical_results, only: %i[index create], controller: :candidate_medical_results
          resource :medical_skip, only: :create, controller: :candidate_medical_skips
          resources :visa_decisions, only: %i[index create], controller: :candidate_visa_decisions do
            resource :visa_copy_access, only: :create, controller: :candidate_visa_decision_visa_copy_accesses
          end
          resource :workflow_corrections, only: :show, controller: :candidate_workflow_corrections do
            patch :medical_appointment
            patch :qvc_appointment
            patch :flight_detail
            patch :visa_copy
          end
          resource :flight_detail, only: %i[show create update], controller: :candidate_flight_details do
            resource :ticket_access, only: :create, controller: :candidate_flight_detail_ticket_accesses
            resource :boarding_pass_access, only: :create,
                                            controller: :candidate_flight_detail_boarding_pass_accesses
            resource :boarding_pass_rejection, only: :create,
                                               controller: :candidate_flight_detail_boarding_pass_rejections
          end
          resources :ai_calls, only: %i[index create], controller: :candidate_ai_calls
          resources :sms_messages, only: %i[index create], controller: :candidate_sms_messages
          resource :sms_sender, only: :update, controller: :candidate_sms_senders
          resources :otps, only: %i[index create], controller: :candidate_otps
          resources :notifications, only: :index, controller: :candidate_notifications
          resource :document_archive, only: :show, controller: :candidate_document_archives
          resources :uploaded_documents, only: :index, controller: :candidate_uploaded_documents do
            post :access, on: :member
          end
        end
        resources :candidate_documents, only: [] do
          resource :access, only: :create, controller: :document_accesses
          resources :rejections, only: :create, controller: :document_rejections
          resources :verifications, only: :create, controller: :document_verifications
          resources :checks, only: :create, controller: :document_checks
          resource :extraction, only: :show, controller: :candidate_document_extractions
        end
        resources :audit_events, only: :index
        resources :team_members, only: :index do
          resource :access, only: %i[show update], controller: :team_member_accesses
        end
        # The developer's access control page: tiers, their default levels, modules and rules.
        resource :access_control, only: :show
        resources :staff_tiers, only: %i[create update], param: :code do
          resource :default_levels, only: :update, controller: :staff_tier_default_levels
        end
        resources :access_modules, only: :update, param: :code
        resource :access_control_setting, only: :update
        # The tiers the signed-in staff member may give on the Users page.
        resources :staff_roles, only: :index
        resources :job_logs, only: :index
        namespace :authentication_logs do
          resources :candidates, only: %i[index show] do
            get :export, on: :collection, to: 'candidate_exports#show'
          end
          resources :staff, only: %i[index show]
        end
        resources :communications, only: :index
        resources :ai_calls, only: %i[index show] do
          resource :review, only: :create, controller: :ai_call_reviews
        end
        resources :workflow_stage_call_scripts, only: %i[index update], param: :workflow_stage_code
        resource :ai_call_operational_settings, only: %i[show update]
        resources :robocall_voices, only: %i[index create update]
        resources :bulk_calls, only: %i[index show create] do
          get :candidates, on: :collection
          get :export, on: :collection, to: 'bulk_call_exports#show'
        end
        resources :bulk_sms, only: %i[index show create], controller: :bulk_sms do
          get :candidates, on: :collection
          get :templates, on: :collection
          get :export, on: :collection, to: 'bulk_sms_exports#show'
        end
        resource :app_notification_setting, only: %i[show update]
        resource :push_permission_prompt, only: %i[show update]
        resources :candidate_notification_settings, only: %i[index update], param: :message_code
        resources :app_announcements, only: %i[index show create] do
          resources :recipients, only: :index, controller: :app_announcement_recipients
        end
        resources :app_announcement_audiences, only: :create
        resources :document_downloads, only: %i[index show create destroy] do
          get :candidates, on: :collection, to: 'document_download_candidates#index'
          resource :access, only: :create, controller: :document_download_accesses
          resource :retry, only: :create, controller: :document_download_retries
        end
        resources :document_approvals, only: %i[show create] do
          get :candidates, on: :collection, to: 'document_approval_candidates#index'
          post :preview, on: :collection, to: 'document_approval_previews#create'
        end
        resources :bulk_stage_updates, only: %i[index show create] do
          get :candidates, on: :collection, to: 'bulk_stage_update_candidates#index'
          post :preview, on: :collection, to: 'bulk_stage_update_previews#create'
        end
        resources :sms_contact_groups, only: %i[index create update destroy] do
          resources :members, only: :destroy, controller: :sms_contact_group_members
        end
        resources :sms_contact_imports, only: %i[index create] do
          get :rows, on: :member
        end
        resources :sms_contacts, only: %i[index create update destroy] do
          get :templates, on: :collection
        end
        resources :sms_contact_batches, only: %i[index create]
        resources :training_videos, only: %i[index create update destroy] do
          post :upload, on: :collection
        end
        resource :onboarding_fee_setting, only: %i[show update]
        resource :support_setting, only: %i[show update]
        resource :medical_appointment_setting, only: %i[show update]
        resource :qvc_appointment_setting, only: %i[show update]
        resource :flight_detail_setting, only: %i[show update]
        resource :app_feature_setting, only: %i[show update]
        resources :sms_templates, only: %i[index create update destroy], param: :message_code
        resources :system_database_backups, only: :index do
          resource :access, only: :create, controller: :system_database_backup_accesses
        end
        resource :dashboard, only: :show, controller: :dashboards
        resource :mps_dashboard, only: :show, controller: :mps_dashboards
        resource :management_dashboard, only: :show, controller: :management_dashboards
        resources :reports, only: %i[index show], param: :report_type do
          get :export, on: :member
        end
      end

      # Before `resources :users`, so PATCH /users/profile isn't read as /users/:id.
      namespace :users do
        resource :profile, only: %i[show update] do
          resource :photo, only: %i[update destroy], controller: :profile_photos
        end
      end

      resources :users, only: %i[index create update] do
        resource :password, only: :update, controller: 'users/passwords'
      end
      resource :user_invitation, only: :update

      namespace :payments do
        scope 'hosted_checkout/:provider_code' do
          get :return, to: 'hosted_checkout_returns#show'
          post :return, to: 'hosted_checkout_returns#create'
          post :callback, to: 'hosted_checkout_callbacks#create'
        end
      end

      namespace :ai_calls do
        post 'elevenlabs/webhooks/post_call', to: 'elevenlabs/post_call_webhooks#create'
        post 'elevenlabs/webhooks/conversation_initiation', to: 'elevenlabs/conversation_initiation_webhooks#create'
        post 'elevenlabs/tools/:tool_name', to: 'elevenlabs/tool_calls#create'
      end

      get 'health/live', to: 'health#live'
      get 'health/ready', to: 'health#ready'
    end
  end

  get 'up' => 'rails/health#show', as: :rails_health_check

  # The only Active Storage routes the app uses (config.active_storage.draw_routes is off).
  # Each needs a signed, expiring id or token: the time-limited document and photo links,
  # and the Disk service's own download/upload URLs (development and test; S3 needs none).
  # The open direct-upload route is deliberately not drawn.
  scope ActiveStorage.routes_prefix do
    get '/blobs/proxy/:signed_id/*filename' => 'active_storage/blobs/proxy#show', as: :rails_service_blob_proxy
    get '/disk/:encoded_key/*filename' => 'active_storage/disk#show', as: :rails_disk_service
    put '/disk/:encoded_token' => 'active_storage/disk#update', as: :update_rails_disk_service
  end
end
