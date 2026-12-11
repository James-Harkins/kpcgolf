class PlatformMailer < ApplicationMailer
  helper :application # for the markdown() helper in the template

  # A platform-wide broadcast from the operator. Unlike GolferMailer#announcement this is not
  # tied to any one club, so it greets by the account's first name and the shared card footer
  # falls back to "KPC Golf" (no club name, no pay instructions).
  def broadcast(account, subject, body)
    @account = account
    @subject = subject
    @body    = body
    mail(to: @account.email, subject: subject)
  end
end
