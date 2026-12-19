# Sends one GolferMailer message per golfer, spaced out to stay under Resend's
# rate limit. Used for any mail that goes to many people so the web request (or
# rake task) that triggers it returns immediately. The extra args are the same
# for every recipient, so per-golfer mailers look their context up from the
# golfer plus a shared argument (e.g. the trip) rather than a per-golfer record.
class BulkMailJob < ApplicationJob
  queue_as :default

  SEND_INTERVAL = 0.6

  def perform(mailer_method, golfer_ids, *args)
    Golfer.where(id: golfer_ids).find_each do |golfer|
      begin
        message = GolferMailer.public_send(mailer_method, golfer, *args)
        # Surface delivery rejections (e.g. a Resend error) to the rescue below so a failed
        # send is logged instead of silently swallowed. Scoped to this message only, so
        # transactional mail sent elsewhere keeps the app's global raise_delivery_errors setting.
        message.raise_delivery_errors = true
        message.deliver_now
        Rails.logger.info("BulkMailJob #{mailer_method} delivered to golfer #{golfer.id} <#{golfer.email}>")
      rescue StandardError => e
        Rails.logger.error("BulkMailJob #{mailer_method} to golfer #{golfer.id} failed: #{e.class}: #{e.message}")
      end
      sleep(SEND_INTERVAL)
    end
  end
end
