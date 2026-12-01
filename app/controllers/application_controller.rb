class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :current_account, :logged_in?

  private

  def current_account
    @current_account ||= Account.find_by(id: session[:account_id]) if session[:account_id]
  end

  def logged_in?
    current_account.present?
  end

  def require_account
    return if logged_in?

    redirect_to login_path, alert: "Please sign in to continue."
  end

  def log_in(account)
    reset_session
    session[:account_id] = account.id
    @current_account = account
  end

  def log_out
    reset_session
    @current_account = nil
  end
end
