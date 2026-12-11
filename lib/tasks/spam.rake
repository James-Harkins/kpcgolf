namespace :spam do
  URL_SQL = 'https?://|www\\.'.freeze

  desc "Report suspicious signups from the public funnel (links in names, ghost clubs). Read-only."
  task scan: :environment do
    puts "== Clubs with a link in the name =="
    Club.where("name ~* ?", URL_SQL).find_each do |club|
      puts "  #{club.slug}  #{club.name.inspect}  owner=#{club.owner&.email}  created=#{club.created_at.to_date}"
    end

    puts "\n== Clubs with no trips and at most one member (possible ghost signups) =="
    Club.left_joins(:trips).where(trips: { id: nil }).distinct.find_each do |club|
      next if club.golfers.count > 1

      puts "  #{club.slug}  #{club.name.inspect}  owner=#{club.owner&.email}  created=#{club.created_at.to_date}"
    end

    puts "\n== Accounts with a link in a name field =="
    Account.where("first_name ~* ? OR last_name ~* ?", URL_SQL, URL_SQL).find_each do |account|
      puts "  #{account.email}  #{account.name.inspect}"
    end

    puts "\n== Concierge inquiries with a link (should be blocked at submit) =="
    ConciergeInquiry.where("message ~* ? OR name ~* ?", URL_SQL, URL_SQL).find_each do |inq|
      puts "  #{inq.email}  #{inq.name.inspect}"
    end

    puts "\nTo remove one of these, run:  rails spam:remove_club[SLUG]"
  end

  desc "Remove a spam/ghost club and its orphaned owner account. Usage: rails spam:remove_club[SLUG]"
  task :remove_club, [ :slug ] => :environment do |_t, args|
    club = Club.find_by(slug: args[:slug])
    abort "No club with slug #{args[:slug].inspect}." unless club
    # Guard against nuking a real club: this path only cleans up empty spam/ghost signups.
    abort "#{club.slug} has trips; refusing. Remove it by hand if you really mean to." if club.trips.exists?

    owner_account = club.owner&.account
    # delete_all is a raw delete that skips Golfer's last-owner guard (which otherwise aborts
    # destroying a club's sole owner). Safe here because a trip-less club's golfers have no
    # golfer_trips / nights / rounds to orphan.
    club.golfers.delete_all
    club.destroy!
    owner_account.destroy! if owner_account && owner_account.golfers.reload.none?
    puts "Removed #{args[:slug]}. Clubs now: #{Club.count}"
  end
end
