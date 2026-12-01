class ApplicationMailer < ActionMailer::Base
  default from: ENV.fetch("MAILER_FROM", "KPC <no-reply@kpc.golf>")
  layout "mailer"
end
