namespace :emails do
  desc "Daily: fan pre-trip and deposit reminders out across every club's active trips"
  task send_reminders: :environment do
    today = Date.current
    Club.find_each do |club|
      club.active_trips.each do |trip|
        trip.dispatch_trip_reminders(today: today)
        trip.dispatch_deposit_reminders(today: today)
      end
    end
  end

  desc "Weekly: fan the bed-availability blast (and admin count report) out across every club's active trips"
  task send_bed_availability: :environment do
    Club.find_each do |club|
      club.active_trips.each(&:dispatch_bed_availability)
    end
  end
end
