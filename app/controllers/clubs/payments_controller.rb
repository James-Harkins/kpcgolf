module Clubs
  # The payments ledger: signed rows against a golfer_trip (positive = payment,
  # negative = return). Every mutation recomputes the golfer_trip's balance + is_paid.
  # Admins only; lookups scoped through current_club so no club touches another's ledger.
  class PaymentsController < BaseController
    before_action :require_admin
    before_action :set_golfer_trip
    before_action :ensure_editable

    def create
      amount = signed_amount
      return redirect_back_with_error if amount.nil?
      return redirect_overdrawn if @golfer_trip.total_paid + amount < 0

      was_paid = @golfer_trip.is_paid?
      payment = @golfer_trip.payments.create!(amount: amount)
      @golfer_trip.recompute_balance!
      notify_payment(payment, was_paid)
      redirect_to finances_path, notice: "Recorded #{amount.negative? ? 'return' : 'payment'}."
    end

    def update
      amount = signed_amount
      return redirect_back_with_error if amount.nil?

      payment = @golfer_trip.payments.find(params[:id])
      return redirect_overdrawn if @golfer_trip.total_paid - payment.amount + amount < 0

      payment.update!(amount: amount)
      @golfer_trip.recompute_balance!
      redirect_to finances_path, notice: "Updated payment."
    end

    def destroy
      payment = @golfer_trip.payments.find(params[:id])
      payment.destroy!
      @golfer_trip.recompute_balance!
      redirect_to finances_path, notice: "Removed payment."
    end

    private

    # The golfer hears about money coming in and about reaching a zero balance, but
    # not about ledger corrections (edit/destroy), which aren't golfer-facing events.
    def notify_payment(payment, was_paid)
      GolferMailer.payment_received(@golfer_trip, payment).deliver_later if payment.amount.positive?
      GolferMailer.balance_paid(@golfer_trip).deliver_later if !was_paid && @golfer_trip.is_paid?
    end

    def set_golfer_trip
      @golfer_trip = current_club.golfer_trips.find(params[:golfer_trip_id])
    end

    def ensure_editable
      return unless @golfer_trip.trip.settled?

      redirect_to finances_path, alert: "This trip is settled. Unsettle it to change payments."
    end

    # Positive magnitude from the form; the server owns the sign so a return can't be
    # submitted as a positive payment or vice versa.
    def signed_amount
      magnitude = params[:amount].to_s.to_d
      return nil unless magnitude.positive?

      params[:direction] == "return" ? -magnitude : magnitude
    end

    def finances_path
      club_finances_path(current_club, trip_id: @golfer_trip.trip_id, anchor: "gt-#{@golfer_trip.id}")
    end

    def redirect_back_with_error
      redirect_to finances_path, alert: "Enter an amount greater than zero."
    end

    # A return can never pull net paid below zero; that only produced a nonsensical
    # balance larger than the cost and a deposit that reads as unmet.
    def redirect_overdrawn
      redirect_to finances_path, alert: "A return can't be more than the amount already paid."
    end
  end
end
