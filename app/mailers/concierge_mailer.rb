class ConciergeMailer < ApplicationMailer
  def inquiry(name:, email:, group_size:, message:)
    @name = name
    @email = email
    @group_size = group_size
    @message = message
    mail(
      to: ENV.fetch("CONCIERGE_INBOX", "admin@kpc.golf"),
      reply_to: email,
      subject: "Concierge inquiry from #{name}"
    )
  end
end
