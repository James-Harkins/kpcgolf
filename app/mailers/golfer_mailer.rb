class GolferMailer < ApplicationMailer
  helper :application # for the money() currency helper in the templates

  # Sent to a golfer when they register for a trip.
  def trip_signup(golfer_trip)
    assign_context(golfer_trip)
    load_itinerary
    mail(to: @golfer.email, subject: "You're in for #{@trip.name}")
  end

  # Sent to each club admin when a non-admin golfer signs up.
  def signup_notification(admin, golfer_trip)
    @admin = admin
    assign_context(golfer_trip)
    load_itinerary
    @finances_url = club_finances_url(@club, trip_id: @trip.id)
    mail(to: @admin.email, subject: "#{@golfer.display_name} signed up for #{@trip.name}")
  end

  # Sent to a golfer when a payment is recorded against their balance.
  def payment_received(golfer_trip, payment)
    @payment = payment
    assign_context(golfer_trip)
    mail(to: @golfer.email, subject: "Payment received for #{@trip.name}")
  end

  # Sent to a golfer when their balance reaches zero.
  def balance_paid(golfer_trip)
    assign_context(golfer_trip)
    mail(to: @golfer.email, subject: "You're all paid up for #{@trip.name}")
  end

  # A club admin's broadcast to one of the club's golfers. Markdown body. Fanned out
  # one message per golfer through BulkMailJob so the compose request returns at once.
  def announcement(golfer, subject, body)
    @golfer  = golfer
    @subject = subject
    @body    = body
    @club    = golfer.club
    mail(to: @golfer.email, subject: subject)
  end

  # Sent when an owner adds a golfer by hand: a link to set their password and get in.
  def welcome(account, club, token)
    @account = account
    @club = club
    @set_password_url = edit_password_reset_url(token)
    mail(to: account.email, subject: "You're in #{club.name} on KPC")
  end

  # Sent when someone requests a password reset.
  def password_reset(account, token)
    @account = account
    @reset_url = edit_password_reset_url(token)
    mail(to: account.email, subject: "Reset your KPC password")
  end

  private

  def assign_context(golfer_trip)
    @golfer_trip = golfer_trip
    @golfer = golfer_trip.golfer
    @trip = golfer_trip.trip
    @club = @trip.club
  end

  def load_itinerary
    @nights = @golfer.nights.where(trip_id: @trip.id).order(:stay_on)
    @rounds = @golfer.rounds.where(trip_id: @trip.id).order(:plays_on)
  end
end
