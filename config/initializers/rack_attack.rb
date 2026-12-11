# Rate limiting / abuse protection for the public and auth endpoints. The Rack::Attack
# middleware is auto-inserted by its Railtie; this file defines the rules. Disabled under
# the test suite, which fires many requests from one IP and would otherwise trip the
# blanket throttle.
Rack::Attack.enabled = false if Rails.env.test?

# Self-contained counter store so throttling does not depend on the app's cache backend.
Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new

class Rack::Attack
  # Never throttle the health check.
  safelist("allow /up") { |req| req.path == "/up" }

  # Blanket per-IP request cap (static assets excluded).
  throttle("req/ip", limit: 300, period: 5.minutes) do |req|
    req.ip unless req.path.start_with?("/assets")
  end

  # Login attempts, by IP and by submitted email, to blunt credential stuffing.
  throttle("login/ip", limit: 10, period: 1.minute) do |req|
    req.ip if req.path == "/login" && req.post?
  end
  throttle("login/email", limit: 10, period: 1.minute) do |req|
    req.params["email"].to_s.downcase.presence if req.path == "/login" && req.post?
  end

  # Password reset requests, by IP and by email, to stop reset-email bombing.
  throttle("pwreset/ip", limit: 5, period: 1.hour) do |req|
    req.ip if req.path == "/password_resets" && req.post?
  end
  throttle("pwreset/email", limit: 5, period: 1.hour) do |req|
    req.params["email"].to_s.downcase.presence if req.path == "/password_resets" && req.post?
  end

  # Public funnel: starting a club, joining by invite, and concierge inquiries.
  throttle("startclub/ip", limit: 5, period: 1.hour) do |req|
    req.ip if req.post? && req.path == "/clubs"
  end
  throttle("join/ip", limit: 10, period: 1.hour) do |req|
    req.ip if req.post? && req.path.match?(%r{\A/c/[^/]+/join\z})
  end
  throttle("concierge/ip", limit: 5, period: 1.hour) do |req|
    req.ip if req.post? && req.path == "/concierge"
  end

  # Plain-text 429 for throttled clients.
  self.throttled_responder = lambda do |_req|
    [ 429, { "Content-Type" => "text/plain" }, [ "Too many requests. Slow down and try again shortly.\n" ] ]
  end
end
