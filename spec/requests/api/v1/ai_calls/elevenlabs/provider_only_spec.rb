# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API V1 AI Calls ElevenLabs endpoints with RoboCall as the provider', type: :request do
  %w[
    /api/v1/ai_calls/elevenlabs/webhooks/post_call
    /api/v1/ai_calls/elevenlabs/webhooks/conversation_initiation
    /api/v1/ai_calls/elevenlabs/tools/verify_caller_identity
  ].each do |path|
    it "answers not found at #{path}" do
      with_env('AI_VOICE_PROVIDER' => 'robocall') do
        post path, params: {}.to_json, headers: { 'CONTENT_TYPE' => 'application/json' }
      end

      expect(response).to have_http_status(:not_found)
    end
  end
end
