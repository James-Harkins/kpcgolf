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
        GolferMailer.public_send(mailer_method, golfer, *args).deliver_now
      rescue StandardError => e
        Rails.logger.error("BulkMailJob #{mailer_method} to golfer #{golfer.id} failed: #{e.class}: #{e.message}")
      end
      sleep(SEND_INTERVAL)
    end
  end
end
