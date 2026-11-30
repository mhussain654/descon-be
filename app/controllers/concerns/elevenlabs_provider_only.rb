# frozen_string_literal: true

# ElevenLabs' webhook and tool endpoints answer only while ElevenLabs is the
# voice provider (AI_VOICE_PROVIDER=elevenlabs). With RoboCall, the default,
# they are not found, so nothing public listens that the app does not use.
module ElevenlabsProviderOnly
  extend ActiveSupport::Concern

  included do
    before_action :require_elevenlabs_provider!
  end

  private

  def require_elevenlabs_provider!
    raise NotFoundError if ::AiCalls::Configuration.new.robocall?
  end
end
