# Sends one PlatformMailer#broadcast per account for an operator (platform-wide) broadcast,
# spaced out to stay under Resend's rate limit so the compose request returns immediately.
# Account-based rather than golfer-based (like BulkMailJob) because a platform broadcast is
# deduped by person: a multi-club account is one recipient, emailed once.
class PlatformBroadcastJob < ApplicationJob
  queue_as :default

  SEND_INTERVAL = 0.6

  def perform(account_ids, subject, body)
    Account.where(id: account_ids).find_each do |account|
      begin
        message = PlatformMailer.broadcast(account, subject, body)
        message.raise_delivery_errors = true
        message.deliver_now
        Rails.logger.info("PlatformBroadcastJob delivered to account #{account.id} <#{account.email}>")
      rescue StandardError => e
        Rails.logger.error("PlatformBroadcastJob to account #{account.id} failed: #{e.class}: #{e.message}")
      end
      sleep(SEND_INTERVAL)
    end
  end
end
