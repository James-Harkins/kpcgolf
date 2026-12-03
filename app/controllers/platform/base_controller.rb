module Platform
  # The platform-operator surface (James's superuser dashboard). This is the ONE place
  # that reads across tenants, so it lives entirely outside /c/:club_slug and the
  # ClubScoped concern, behind its own hard gate: the account must be on the
  # PLATFORM_ADMIN_EMAILS allowlist. A non-allowlisted or logged-out visitor gets a 404
  # (we don't reveal the route exists). The whole surface is strictly READ-ONLY; it never
  # mutates another club's data and never relaxes the normal tenant-isolation guards.
  class BaseController < ApplicationController
    before_action :require_platform_admin

    private

    def require_platform_admin
      raise ActiveRecord::RecordNotFound unless platform_admin?
    end
  end
end
