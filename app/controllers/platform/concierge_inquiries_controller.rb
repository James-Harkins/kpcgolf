module Platform
  # Near-term revenue leads from the "want us to run it?" CTA, grouped by pipeline stage.
  # The operator works a lead here: move its status and keep notes. Scoped to `real` so
  # reserved-domain test leads stay out of the view and can't be edited (they 404).
  class ConciergeInquiriesController < BaseController
    before_action :set_inquiry, only: :update

    def index
      @inquiries = ConciergeInquiry.real.order(created_at: :desc)
    end

    def update
      if @inquiry.update(inquiry_params)
        redirect_to platform_concierge_inquiries_path, notice: "Updated #{@inquiry.name}."
      else
        redirect_to platform_concierge_inquiries_path, alert: @inquiry.errors.full_messages.to_sentence
      end
    end

    private

    def set_inquiry
      @inquiry = ConciergeInquiry.real.find(params[:id])
    end

    def inquiry_params
      permitted = params.require(:concierge_inquiry).permit(:status, :notes)
      # The stage comes from a fixed dropdown; drop an unknown value (tampering) rather than
      # letting the enum assignment raise, so a legitimate notes edit still saves.
      permitted.delete(:status) if permitted[:status].present? && !ConciergeInquiry.statuses.key?(permitted[:status])
      permitted
    end
  end
end
