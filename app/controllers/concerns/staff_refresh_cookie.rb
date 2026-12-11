# frozen_string_literal: true

# Keeps a staff member's refresh token in an HttpOnly cookie instead of the
# response body, so page scripts never see it (OWASP session management; the
# IETF "OAuth 2.0 for Browser-Based Apps" guidance) and every tab of the same
# browser shares one sign-in.
#
# The cookie is:
# - HttpOnly: unreadable from JavaScript, so an injected script cannot copy it.
# - SameSite=Strict: never sent on a request another site starts.
# - Path=/api/v1/auth: sent only to sign-in, refresh and sign-out.
# - Secure in production (and on any HTTPS request).
# - A session cookie (no expiry): the browser drops it when it closes, while
#   the token itself still expires server-side (RefreshToken::EXPIRY_WINDOW).
#
# Requests that use it must come from the app's own pages: a request whose
# Origin header names another site is refused, on top of SameSite.
module StaffRefreshCookie
  extend ActiveSupport::Concern

  COOKIE_NAME = 'descon_staff_refresh'
  COOKIE_PATH = '/api/v1/auth'

  included do
    include ActionController::Cookies
  end

  private

  def write_staff_refresh_cookie(raw_token)
    cookies[COOKIE_NAME] = {
      value: raw_token, httponly: true, same_site: :strict, path: COOKIE_PATH,
      secure: Rails.env.production? || request.ssl?
    }
  end

  def clear_staff_refresh_cookie
    cookies.delete(COOKIE_NAME, path: COOKIE_PATH, same_site: :strict, secure: Rails.env.production? || request.ssl?)
  end

  def staff_refresh_cookie = cookies[COOKIE_NAME].to_s

  # Refuses a cookie-authenticated request started by a page on another site.
  # Browsers send Origin on every POST and DELETE; a client without one (not
  # a browser) cannot be tricked into sending the cookie in the first place.
  def require_trusted_origin!
    origin = request.origin
    return if origin.blank? || trusted_origins.include?(origin)

    raise ForbiddenError.new(message: I18n.t('api.errors.untrusted_origin'))
  end

  def trusted_origins = Rails.application.config.x.trusted_frontend_origins + [request.base_url]
end
