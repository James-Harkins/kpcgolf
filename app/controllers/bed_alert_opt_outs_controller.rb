# The public, no-login opt-out flow for the weekly bed-availability email. The
# signed token in the link carries the golfer and trip, so there's nothing to look
# up from params and no club session involved: GET confirms, POST records the opt-out.
class BedAlertOptOutsController < ApplicationController
  before_action :load_parties

  def show
  end

  def create
    BedAlertOptOut.find_or_create_by!(golfer: @golfer, trip: @trip)
  end

  private

  def load_parties
    @golfer, @trip = BedAlertOptOut.parties_for(params[:token])
    render :invalid, status: :not_found unless @golfer
  end
end
