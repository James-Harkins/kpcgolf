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
