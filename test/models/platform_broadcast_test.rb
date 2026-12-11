require "test_helper"

# The operator (platform-wide) broadcast resolver: audience -> deduped, .real-scoped set of
# recipient accounts, with the whole-list "everyone" audience confirmation-gated and individual
# ids honored only when that audience is active.
class PlatformBroadcastTest < ActiveSupport::TestCase
  setup do
    pw = "longenoughpass1"

    # Real club A with an owner, an admin, and a default member.
    @club_a = Club.create!(name: "North Jersey")
    @tony   = acct("tony@example.com", pw)
    Golfer.create!(account: @tony, club: @club_a, role: :owner)
    @paulie = acct("paulie@example.com", pw)
    Golfer.create!(account: @paulie, club: @club_a, role: :admin)
    @chris  = acct("chris@example.com", pw)
    Golfer.create!(account: @chris, club: @club_a, role: :default)

    # A reserved-domain (demo) account that is nonetheless a member of a real club: excluded
    # by the account-side .real scope even though the club is real.
    @junk = acct("junk@tester.test", pw)
    Golfer.create!(account: @junk, club: @club_a, role: :default)

    # Real club B: a new owner, plus Paulie again (multi-club -> must dedupe to one person).
    @club_b  = Club.create!(name: "New York")
    @carmine = acct("carmine@example.com", pw)
    Golfer.create!(account: @carmine, club: @club_b, role: :owner)
    Golfer.create!(account: @paulie, club: @club_b, role: :default)

    # A demo club (reserved-domain owner): the whole club stays out of every audience.
    @demo = Club.create!(name: "Demo Crew")
    @demo_owner = acct("boss@dimeo.test", pw)
    Golfer.create!(account: @demo_owner, club: @demo, role: :owner)
  end

  def acct(email, pw)
    Account.create!(first_name: email.split("@").first.titleize, email: email, password: pw)
  end

  def build(**attrs)
    PlatformBroadcast.new({ subject: "Hi", body: "Body" }.merge(attrs))
  end

  test "everyone is every real account in a real club, deduped, demo excluded" do
    ids = build(audience: "everyone", confirm_everyone: "1").recipient_ids
    assert_equal [ @tony, @paulie, @chris, @carmine ].map(&:id).sort, ids.sort
  end

  test "owners is accounts owning at least one real club" do
    ids = build(audience: "owners").recipient_ids
    assert_equal [ @tony, @carmine ].map(&:id).sort, ids.sort
  end

  test "admins is accounts with owner-or-admin in at least one real club" do
    ids = build(audience: "admins").recipient_ids
    assert_equal [ @tony, @carmine, @paulie ].map(&:id).sort, ids.sort
  end

  test "a specific club is that club's real members only" do
    ids = build(audience: "club", club_id: @club_a.id).recipient_ids
    assert_equal [ @tony, @paulie, @chris ].map(&:id).sort, ids.sort
  end

  test "a demo club can never be targeted by club id" do
    bc = build(audience: "club", club_id: @demo.id)
    assert_not bc.valid?
    assert_empty bc.recipient_ids
  end

  test "individual resolves only the checked real accounts" do
    ids = build(audience: "individual", individual_ids: [ @tony.id, @chris.id ]).recipient_ids
    assert_equal [ @tony, @chris ].map(&:id).sort, ids.sort
  end

  test "individual ids pointing at demo or orphan accounts are dropped" do
    ids = build(audience: "individual", individual_ids: [ @tony.id, @junk.id, @demo_owner.id ]).recipient_ids
    assert_equal [ @tony.id ], ids
  end

  test "individual ids are ignored for a non-individual audience" do
    ids = build(audience: "owners", individual_ids: [ @chris.id ]).recipient_ids
    assert_equal [ @tony, @carmine ].map(&:id).sort, ids.sort
  end

  test "everyone is invalid without an explicit confirmation" do
    assert_not build(audience: "everyone").valid?
    assert build(audience: "everyone", confirm_everyone: "1").valid?
  end

  test "individual is invalid with no one checked" do
    assert_not build(audience: "individual", individual_ids: []).valid?
  end

  test "club is invalid without a club id" do
    assert_not build(audience: "club").valid?
  end

  test "subject and body are required and the audience must be known" do
    assert_not build(audience: "owners", subject: "").valid?
    assert_not build(audience: "owners", body: "").valid?
    assert_not build(audience: "nope").valid?
  end
end
