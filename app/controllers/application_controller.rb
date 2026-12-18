class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Absorb the retired kitchenpassclassic.com domain: 301 any request on it to kpc.golf.
  prepend_before_action :redirect_legacy_host

  # Public read-only demo: the flag is sticky only while viewing the demo club; drop it the
  # moment the visitor navigates elsewhere, then block every write from a demo session.
  before_action :end_demo_if_outside_club
  before_action :block_demo_writes

  helper_method :current_account, :logged_in?, :platform_admin?, :authenticated_home_path, :demo_mode?

  private

  LEGACY_HOSTS = %w[kitchenpassclassic.com www.kitchenpassclassic.com].freeze

  def redirect_legacy_host
    return unless LEGACY_HOSTS.include?(request.host)

    redirect_to "https://kpc.golf", status: :moved_permanently, allow_other_host: true
  end

  def current_account
    @current_account ||= Account.find_by(id: session[:account_id]) if session[:account_id]
  end

  def logged_in?
    current_account.present?
  end

  # Whether the signed-in account is on the platform-operator allowlist. Drives the
  # /platform gate and the header link that reveals the dashboard only to James. A read-only
  # demo session never counts, so a public visitor can't reach the cross-tenant operator views
  # even when the demo owner happens to be on the allowlist (e.g. tony@dimeo.test in dev).
  def platform_admin?
    return false if demo_mode?

    current_account&.platform_admin? || false
  end

  # True while the visitor is in the public read-only demo (set by DemoController).
  def demo_mode?
    session[:demo].present?
  end

  # The slug of the club the public demo tours. Read from ENV (no DB hit) so the demo
  # access checks can run before current_club is resolved.
  def demo_club_slug
    ENV.fetch("DEMO_CLUB_SLUG", "north-jersey")
  end

  # The demo is a tour of one club. Keep the flag only while the visitor is on that club's
  # pages (or the /demo entry point); as soon as they land anywhere else, the marketing home,
  # the signup flow, drop it so the demo banner and read-only mode don't follow them out.
  def end_demo_if_outside_club
    return unless demo_mode?
    return if controller_name == "demo"
    return if params[:club_slug] == demo_club_slug

    session.delete(:demo)
  end

  # In a demo session, allow only safe requests (and signing out); bounce any write with a
  # friendly nudge instead of mutating the shared sample data.
  def block_demo_writes
    return unless demo_mode?
    return if request.get? || request.head?
    return if controller_name == "sessions" # let the visitor sign out / back in

    redirect_back fallback_location: root_path, status: :see_other,
                  alert: "You're in a live read-only demo, so changes are turned off. Start your own club to make it real."
  end

  def require_account
    return if logged_in?
    # A public demo visitor has no account but may read the demo club's pages.
    return if demo_mode? && params[:club_slug] == demo_club_slug

    redirect_to login_path, alert: "Please sign in to continue."
  end

  def log_in(account)
    reset_session
    session[:account_id] = account.id
    # A signed companion cookie the ActionCable Connection can read (the encrypted
    # session cookie isn't decodable outside the session middleware). Given a matching
    # 30-day expiry so it persists across browser restarts like the session itself.
    cookies.signed[:cable_account_id] = { value: account.id, httponly: true, expires: 30.days.from_now }
    @current_account = account
  end

  def log_out
    cookies.delete(:cable_account_id)
    reset_session
    @current_account = nil
  end

  # Where to send an account after it authenticates: straight into its club when it has
  # exactly one, otherwise the club picker (which also handles the no-club case).
  def post_auth_path
    memberships = current_account.golfers.includes(:club).to_a
    memberships.one? ? club_dashboard_path(memberships.first.club) : clubs_path
  end

  # Where the header logo sends a signed-in account: the club they're currently in, else
  # their single club's dashboard, else the picker. Never the public landing page, which
  # is reserved for the root URL and the post-logout redirect.
  def authenticated_home_path
    return club_dashboard_path(@current_club) if @current_club

    post_auth_path
  end

  # On the public signup paths, a "has already been taken" email error confirms to a
  # stranger that an address is registered. Swap it for a neutral nudge to sign in or
  # reset, which pairs with the forgot-password link, so we don't leak account existence.
  def scrub_email_enumeration(account)
    return unless account.errors.of_kind?(:email, :taken)

    account.errors.delete(:email, :taken)
    account.errors.add(:base, "If you already have an account, sign in or reset your password instead.")
  end
end
