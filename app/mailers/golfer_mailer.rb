class GolferMailer < ApplicationMailer
  helper :application # for the money() currency helper in the templates

  # Staged deposit-reminder copy (header emoji/heading + subject) keyed by stage. The body
  # paragraph for each stage lives in deposit_reminder.html/text.erb. Stages fire at the
  # leads in Trip#deposit_reminder_schedule; the final call on the due date is separate.
  DEPOSIT_REMINDER_STAGES = {
    1 => { emoji: "💸", heading: "Deposit season is open",
           subject: ->(trip) { "Deposit time for #{trip.name}" } },
    2 => { emoji: "⏳", heading: "Ten days to the deposit deadline",
           subject: ->(trip) { "Ten days left on your #{trip.name} deposit" } },
    3 => { emoji: "⏰", heading: "Deposit deadline is tomorrow",
           subject: ->(trip) { "Last day before the #{trip.name} deposit deadline" } }
  }.freeze

  # Staged unpaid-balance reminder copy (header emoji/heading + subject) keyed by stage. The
  # body paragraph for each stage lives in balance_reminder.html/text.erb; stage 5 is a bare
  # send-off. Stages fire from Trip#balance_reminder_stage.
  BALANCE_REMINDER_STAGES = {
    1 => { emoji: "🏌️", heading: "Looking ahead",
           subject: ->(trip) { "Your #{trip.name} balance" } },
    2 => { emoji: "⛳", heading: "Six weeks to go",
           subject: ->(trip) { "#{trip.name} is about six weeks away" } },
    3 => { emoji: "⏳", heading: "One week to the deadline",
           subject: ->(trip) { "One week until your #{trip.name} balance is due" } },
    4 => { emoji: "⏰", heading: "Due tomorrow",
           subject: ->(trip) { "Your #{trip.name} balance is due tomorrow" } },
    5 => { emoji: "🚨", heading: "Due today",
           subject: ->(trip) { "Your #{trip.name} balance is due today" } }
  }.freeze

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
    mail(to: @admin.email, subject: "#{@golfer.email_name} signed up for #{@trip.name}")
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
    @greeting = club.golfers.find_by(account_id: account.id)&.email_name || account.first_name
    @set_password_url = edit_password_reset_url(token)
    mail(to: account.email, subject: "You're in #{club.name} on KPC")
  end

  # Sent when a new account signs up (start a club, or join by invite) and must confirm its
  # email before it can sign in.
  def confirm_email(account, token)
    @account = account
    @greeting = account.first_name
    @confirm_url = confirmation_url(token)
    mail(to: account.email, subject: "Confirm your email for KPC")
  end

  # Sent when someone requests a password reset.
  def password_reset(account, token)
    @account = account
    @greeting = account.golfers.order(:id).first&.email_name || account.first_name
    @reset_url = edit_password_reset_url(token)
    @reset_window_hours = Account.password_reset_window.in_hours.to_i
    mail(to: account.email, subject: "Reset your KPC password")
  end

  # --- Automated reminders (fanned out per club's active trips by emails.rake) ---
  # Each takes (golfer, trip) so BulkMailJob can fan a batch out with one shared trip.

  # One month out, to golfers who are paid in full.
  def trip_reminder_paid(golfer, trip)
    assign_trip_context(golfer, trip)
    load_itinerary
    mail(to: @golfer.email, subject: "One month out: #{@trip.name}")
  end

  # The staged unpaid-balance cadence, keyed to the trip's final payment due date (see
  # Trip#dispatch_balance_reminders). Stage drives the subject, header, and body copy; the
  # final stage (5, the due date itself) is a bare send-off.
  def balance_reminder(golfer, trip, stage = 1)
    assign_trip_context(golfer, trip)
    load_balance
    @stage = stage
    meta = BALANCE_REMINDER_STAGES.fetch(stage, BALANCE_REMINDER_STAGES[1])
    @reminder_emoji = meta[:emoji]
    @reminder_heading = meta[:heading]
    mail(to: @golfer.email, subject: meta[:subject].call(@trip))
  end

  # One week before the deposit deadline, to golfers who haven't met their deposit.
  def deposit_reminder(golfer, trip, stage = 1)
    assign_trip_context(golfer, trip)
    load_deposit
    @stage = stage
    meta = DEPOSIT_REMINDER_STAGES.fetch(stage, DEPOSIT_REMINDER_STAGES[1])
    @reminder_emoji = meta[:emoji]
    @reminder_heading = meta[:heading]
    mail(to: @golfer.email, subject: meta[:subject].call(@trip))
  end

  # On the deposit deadline itself, to golfers who still haven't met it.
  def deposit_final_call(golfer, trip)
    assign_trip_context(golfer, trip)
    load_deposit
    mail(to: @golfer.email, subject: "Deposit due today for #{@trip.name}")
  end

  # The weekly bed-availability blast to an unregistered golfer.
  def bed_availability(golfer, trip)
    @golfer        = golfer
    @trip          = trip
    @club          = trip.club
    @open_spots    = trip.open_bed_spots
    @any_open      = trip.open_bed_spots_any_night.positive?
    @open_by_night = trip.open_bed_spots_by_night
    @register_url  = club_trip_register_url(@club, @trip)
    @opt_out_url   = bed_alert_opt_out_url(token: BedAlertOptOut.token_for(golfer, trip))
    subject =
      if @open_spots.positive?
        "#{@open_spots} #{'bed'.pluralize(@open_spots)} left for #{@trip.name}"
      elsif @any_open
        "No full-week beds left for #{@trip.name}"
      else
        "The house is full for #{@trip.name}"
      end
    mail(to: @golfer.email, subject: subject)
  end

  # The weekly bed-count report to a committee member.
  def bed_count_report(admin, trip)
    @admin               = admin
    @trip                = trip
    @club                = trip.club
    @registered_count    = trip.golfer_trips.count
    @recipient_count     = trip.bed_alert_recipients.count
    @total_spots         = trip.total_bed_spots
    @open_spots          = trip.open_bed_spots
    @open_by_night       = trip.bed_balance_by_night
    @bed_assignments_url = club_trip_bed_assignments_url(@club, @trip)
    mail(to: @admin.email, subject: "Weekly bed count: #{@open_spots} full-week #{'bed'.pluralize(@open_spots)} open for #{@trip.name}")
  end

  # To the committee when a signup takes the trip from open full-week beds to none.
  def bed_capacity_reached(admin, trip)
    @admin               = admin
    @trip                = trip
    @club                = trip.club
    @registered_count    = trip.golfer_trips.count
    @open_by_night       = trip.open_bed_spots_by_night
    @any_open            = trip.open_bed_spots_any_night.positive?
    @bed_assignments_url = club_trip_bed_assignments_url(@club, @trip)
    mail(to: @admin.email, subject: "No full-week beds left for #{@trip.name}")
  end

  private

  # Context for a (golfer, trip) reminder: the golfer's registration on that trip.
  def assign_trip_context(golfer, trip)
    @golfer      = golfer
    @trip        = trip
    @club        = trip.club
    @golfer_trip = golfer.golfer_trips.find_by(trip_id: trip.id)
  end

  def load_deposit
    @deposit_amount    = @golfer_trip.deposit_amount
    @paid_so_far       = @golfer_trip.total_paid
    @deposit_remaining = [ @deposit_amount - @paid_so_far, 0 ].max
    @due_date          = @trip.deposit_due_date
  end

  def load_balance
    @cost        = @golfer_trip.cost
    @paid_so_far = @golfer_trip.total_paid
    @balance_due = @golfer_trip.balance
    @due_date    = @trip.balance_due_date
  end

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
