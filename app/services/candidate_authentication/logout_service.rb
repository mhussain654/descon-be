# frozen_string_literal: true

module CandidateAuthentication
  # Ends a candidate's app session on the server when they sign out: the
  # session the given refresh token belongs to, and every refresh token it
  # still has, are revoked, so a copied token stops working at once rather
  # than when it expires. Identified by the refresh token (not the access
  # token) so it works after the 15-minute access token has expired.
  # Idempotent and silent: an unknown, already revoked or rotated token
  # changes nothing and reveals nothing.
  class LogoutService < ApplicationService
    def initialize(refresh_token:)
      @refresh_token = refresh_token.to_s
    end

    def call
      return if @refresh_token.blank?

      session = CandidateRefreshToken.find_by(token_digest: Digest::SHA256.hexdigest(@refresh_token))&.candidate_session
      session.revoke! if session && !session.revoked?
    end
  end
end
