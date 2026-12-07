# Persist the login session across browser restarts (a bare session cookie with no expiry
# gets purged by privacy-forward mobile browsers like Brave the moment you leave the app,
# which logs you out even with the tab open). Expire after 30 days of inactivity so a stolen
# cookie can't grant indefinite access; the expiry slides forward on each request.
Rails.application.config.session_store :cookie_store,
  key: "_kpcgolf_session",
  expire_after: 30.days,
  same_site: :lax
