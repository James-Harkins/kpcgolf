class DemoController < ApplicationController
  # The public, no-account entry into the read-only demo. Signs the visitor in as the demo
  # club's owner and flags the session read-only (ApplicationController#block_demo_writes),
  # then drops them on the club dashboard with the guided tour queued. Everything they see is
  # real sample data; nothing they click can change it.
  def show
    club = Club.find_by(slug: ENV.fetch("DEMO_CLUB_SLUG", "north-jersey"))
    owner = club&.owner
    return redirect_to root_path, alert: "The demo isn't available right now." unless owner

    log_in(owner.account)
    session[:demo] = true
    redirect_to club_dashboard_path(club, demo_tour: 1)
  end
end
