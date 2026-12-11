module Platform
  # Near-term revenue leads from the "want us to run it?" CTA, newest first.
  class ConciergeInquiriesController < BaseController
    def index
      @inquiries = ConciergeInquiry.real.order(created_at: :desc)
    end
  end
end
