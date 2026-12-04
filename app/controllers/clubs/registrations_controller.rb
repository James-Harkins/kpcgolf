module Clubs
  # A club member signs themselves up for the active trip: pick nights/rounds (or the
  # Whole Enchilada shortcut), and the ported cost calc produces their GolferTrip + balance.
  class RegistrationsController < BaseController
    before_action :set_trip

    def new
      return redirect_blocked if registration_blocked?

      @nights = @trip.nights.order(:stay_on)
      @rounds = @trip.rounds.order(:plays_on)
      # Admins ride free and hold a spot all week, so full nights never block them.
      @full_night_ids = current_golfer.admin_or_owner? ? Set.new : @trip.full_night_ids.to_set
    end

    def create
      return redirect_blocked if registration_blocked?

      reason = selection_error
      return redirect_to(club_trip_register_path(current_club, @trip), alert: reason) if reason

      had_open_spots = @trip.open_bed_spots.positive?
      full_warning = admin_full_night_warning # computed before the signup fills a spot

      golfer_trip = nil
      ActiveRecord::Base.transaction do
        golfer_trip = GolferTripFacade.create_new_golfer_trip(current_golfer, @trip, registration_params)
        golfer_trip.save!
        apply_pricing(golfer_trip)
        golfer_trip.save!
      end

      send_signup_emails(golfer_trip)
      @trip.send_bed_alerts(had_open_spots)
      flash[:alert] = full_warning if full_warning
      redirect_to club_dashboard_path(current_club), notice: "You're signed up for #{@trip.name}."
    end

    private

    # Confirm the signup to the golfer; notify the committee of a non-admin signup.
    def send_signup_emails(golfer_trip)
      GolferMailer.trip_signup(golfer_trip).deliver_later
      return if current_golfer.admin_or_owner?

      current_club.golfers.where(role: [ :admin, :owner ]).find_each do |admin|
        GolferMailer.signup_notification(admin, golfer_trip).deliver_later
      end
    end

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def registration_blocked?
      block_reason.present?
    end

    def block_reason
      return "#{@trip.name} is finished." if @trip.completed?
      if !@trip.registration_open? && !current_golfer.admin_or_owner?
        return "Registration for #{@trip.name} isn't open yet."
      end
      return "You're already signed up for #{@trip.name}." if already_registered?

      nil
    end

    def redirect_blocked
      redirect_to club_dashboard_path(current_club), alert: block_reason
    end

    def already_registered?
      current_golfer.golfer_trips.exists?(trip_id: @trip.id)
    end

    def selection_error
      if @trip.deposit_due_date.present? && !current_golfer.admin_or_owner? &&
         registration_params[:deposit_policy_acknowledged] != "1"
        return "Please acknowledge the deposit policy to sign up."
      end
      return "Pick at least one night or round to sign up." unless full_trip? || something_selected?

      full_night_conflict
    end

    # Default golfers can't book a night that's already at bed capacity, the Whole
    # Enchilada button included. Admins are exempt; nothing blocks until beds exist.
    def full_night_conflict
      return nil if current_golfer.admin_or_owner?

      full_ids = @trip.full_night_ids
      return nil if full_ids.empty?

      clashing = @trip.nights.where(id: full_ids & selected_night_ids).order(:stay_on)
      return nil if clashing.empty?

      names = clashing.map { |n| n.stay_on&.strftime("%A, %b %-d") || "a night" }
      "#{names.to_sentence} #{clashing.one? ? 'is' : 'are'} full. Please pick other nights."
    end

    # Owners/admins bypass the full-night block, so when one claims a spot on a night that was
    # already full, warn them that the house is now over capacity there (to resolve in Beds).
    def admin_full_night_warning
      return nil unless current_golfer.admin_or_owner?

      clashing = @trip.nights.where(id: @trip.full_night_ids & selected_night_ids).order(:stay_on)
      return nil if clashing.empty?

      names = clashing.map { |n| n.stay_on&.strftime("%A, %b %-d") || "a night" }
      "Heads up: #{names.to_sentence} #{clashing.one? ? 'was' : 'were'} already full, so the house is now over capacity. Sort out beds on the Beds page."
    end

    def selected_night_ids
      return @trip.nights.ids if full_trip?

      valid = @trip.nights.ids.map(&:to_s)
      Array(registration_params[:nights]).map(&:to_s).select { |id| valid.include?(id) }.map(&:to_i)
    end

    def full_trip?
      registration_params[:full_trip].present?
    end

    def something_selected?
      Array(registration_params[:nights]).any?(&:present?) ||
        Array(registration_params[:rounds]).any?(&:present?)
    end

    # Owner/admin golfers ride free and hold a bed spot all week; default golfers pay retail.
    def apply_pricing(golfer_trip)
      if current_golfer.admin_or_owner?
        golfer_trip.assign_attributes(cost: 0, balance: 0, is_paid: true, reserved_all_week: true)
      else
        golfer_trip.cost = current_golfer.trip_net_total_cost(@trip.id)
        golfer_trip.balance = golfer_trip.cost
        golfer_trip.is_paid = golfer_trip.cost.zero?
        # Staying every night means holding a bed spot all week, so reserve it automatically.
        golfer_trip.reserved_all_week = golfer_trip.is_full_trip
        golfer_trip.deposit_policy_acknowledged_at = Time.current if @trip.deposit_due_date.present?
      end
    end

    def registration_params
      params.permit(:full_trip, :deposit_policy_acknowledged, nights: [], rounds: [])
    end
  end
end
