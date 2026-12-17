namespace :emails do
  desc "Daily: fan pre-trip and deposit reminders out across every club's active trips"
  task send_reminders: :environment do
    deliver_queued_mail_inline
    today = Date.current
    Club.find_each do |club|
      club.active_trips.each do |trip|
        trip.dispatch_trip_reminders(today: today)
        trip.dispatch_deposit_reminders(today: today)
        trip.dispatch_balance_reminders(today: today)
      end
    end
  end

  desc "Weekly: fan the bed-availability blast (and admin count report) out across every club's active trips"
  task send_bed_availability: :environment do
    deliver_queued_mail_inline
    Club.find_each do |club|
      club.active_trips.each(&:dispatch_bed_availability)
    end
  end

  # The dispatch methods enqueue BulkMailJob via perform_later. In this short-lived rake
  # process the async adapter's thread pool would not drain before exit, so nothing sends.
  # Running inline delivers each message in-process (and keeps BulkMailJob's Resend throttle).
  def deliver_queued_mail_inline
    ActiveJob::Base.queue_adapter = :inline
  end
end
