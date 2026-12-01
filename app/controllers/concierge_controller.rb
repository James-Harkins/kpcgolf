class ConciergeController < ApplicationController
  def new
    @inquiry = ConciergeInquiry.new
  end

  def create
    @inquiry = ConciergeInquiry.new(inquiry_params)
    if @inquiry.valid?
      ConciergeMailer.inquiry(
        name: @inquiry.name,
        email: @inquiry.email,
        group_size: @inquiry.group_size,
        message: @inquiry.message
      ).deliver_later
      redirect_to root_path, notice: "Thanks — we'll be in touch about running your trip."
    else
      flash.now[:alert] = @inquiry.errors.full_messages.to_sentence
      render :new, status: :unprocessable_entity
    end
  end

  private

  def inquiry_params
    params.require(:concierge_inquiry).permit(:name, :email, :group_size, :message)
  end
end
