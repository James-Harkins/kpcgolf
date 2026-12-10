module Clubs
  # Trip expenses paid by committee members, which drive the committee settlement on the
  # finances page. Admin-only; expenses/settlement is a free feature (no premium gate).
  # Scoped through current_club.trips so no club touches another's books.
  class ExpensesController < BaseController
    before_action :require_admin
    before_action :set_trip
    before_action :ensure_editable, only: [ :new, :create, :edit, :update, :destroy ]
    before_action :set_expense, only: [ :edit, :update, :destroy ]
    before_action :block_auto_fee, only: [ :edit, :update, :destroy ]
    before_action :set_payers, only: [ :new, :create, :edit, :update ]

    def index
      @expenses = @trip.expenses.includes(:golfer).order(created_at: :desc)
    end

    def new
      @expense = @trip.expenses.new
    end

    def create
      @expense = @trip.expenses.new(expense_params)
      if @expense.save
        redirect_to club_trip_expenses_path(current_club, @trip), notice: "Expense added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @expense.update(expense_params)
        redirect_to club_trip_expenses_path(current_club, @trip), notice: "Expense updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @expense.destroy
      redirect_to club_trip_expenses_path(current_club, @trip), notice: "Expense removed."
    end

    private

    def set_trip
      @trip = current_club.trips.find(params[:trip_id])
    end

    def ensure_editable
      return unless @trip.settled?

      redirect_to club_finances_path(current_club, trip_id: @trip.id), alert: "This trip is settled. Unsettle it to change expenses."
    end

    def set_expense
      @expense = @trip.expenses.find(params[:id])
    end

    # The card-fee expense is maintained automatically from card payments, so it can't be
    # edited or removed by hand (it would just be rewritten on the next payment).
    def block_auto_fee
      return unless @expense.stripe_fee?

      redirect_to club_finances_path(current_club, trip_id: @trip.id), alert: "Card processing fees are maintained automatically."
    end

    # Who may be credited with fronting an expense. KPC/manual trips settle among the
    # committee, so only committee members can pay; even_split trips settle club-wide, so
    # any golfer registered for the trip can front an expense.
    def set_payers
      @payers =
        if @trip.even_split?
          @trip.golfer_trips.includes(golfer: :account).map(&:golfer)
        else
          current_club.committee.includes(:account).to_a
        end
      @payers.sort_by! { |g| g.display_name.to_s.downcase }
    end

    def expense_params
      params.require(:expense).permit(:description, :amount, :golfer_id)
    end
  end
end
