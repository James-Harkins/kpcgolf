class DemoController < ApplicationController
  # The public, no-account entry into the read-only demo. Does NOT sign anyone in: it clears
  # any existing session and flags a read-only demo (ApplicationController#demo_mode?), then
  # drops the visitor on the demo club's dashboard with the guided tour queued. The visitor
  # browses the club anonymously as a public viewer (ClubScoped grants read access to the demo
  # club and resolves current_golfer to its owner for role-gated pages); every write is bounced
  # by block_demo_writes. Everything they see is real sample data; nothing they touch changes.
  def show
    club = Club.find_by(slug: ENV.fetch("DEMO_CLUB_SLUG", "north-jersey"))
    return redirect_to root_path, alert: "The demo isn't available right now." unless club&.owner

    reset_session
    session[:demo] = true
    redirect_to club_dashboard_path(club, demo_tour: 1)
  end
end
