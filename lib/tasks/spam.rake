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

    puts "\nTo remove one club and its now-orphaned owner account, run:"
    puts %(  rails runner 'c = Club.find_by(slug: "SLUG"); a = c&.owner&.account; c&.destroy!; a&.destroy! if a && a.golfers.reload.none?')
  end
end
