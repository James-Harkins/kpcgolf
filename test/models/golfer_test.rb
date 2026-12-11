require "test_helper"

class GolferTest < ActiveSupport::TestCase
  setup do
    @club = Club.create!(name: "Club A")
    @owner = Golfer.create!(account: account("owner"), club: @club, role: :owner)
  end

  def account(local)
    Account.create!(first_name: local.capitalize, email: "#{local}@example.com", password: "longenoughpass1")
  end

  test "the last owner cannot be destroyed" do
    assert_no_difference "Golfer.count" do
      assert_not @owner.destroy
    end
    assert_includes @owner.errors[:base], "A club must always have an owner."
  end

  test "the last owner cannot be demoted" do
    assert_not @owner.update(role: :admin)
    assert @owner.reload.owner?
  end

  test "an owner can be demoted once another owner exists" do
    second = Golfer.create!(account: account("second"), club: @club, role: :owner)
    assert @owner.update(role: :admin)
    assert second.reload.owner?
  end

  test "a non-owner is unaffected by the guard" do
    member = Golfer.create!(account: account("member"), club: @club, role: :default)
    assert member.destroy
  end

  test "display_name uses the nickname when the club uses nicknames" do
    acct = account("vito")
    acct.update!(first_name: "Vito", last_name: "Spatafore")
    member = Golfer.create!(account: acct, club: @club, role: :default, nickname: "Pillows")
    assert @club.uses_nicknames?
    assert_equal "Pillows", member.display_name
    assert_equal "Pillows", member.email_name
  end

  test "display_name falls back to the full name when the club does not use nicknames" do
    acct = account("vito")
    acct.update!(first_name: "Vito", last_name: "Spatafore")
    member = Golfer.create!(account: acct, club: @club, role: :default, nickname: "Pillows")
    @club.update!(uses_nicknames: false)
    assert_equal "Vito Spatafore", member.reload.display_name
    assert_equal "Vito", member.email_name
  end

  test "a new golfer's walkthrough is pending until marked seen" do
    member = Golfer.create!(account: account("chris"), club: @club, role: :default)
    assert member.walkthrough_pending?
    member.mark_walkthrough_seen!
    assert_not member.reload.walkthrough_pending?
  end

  test "a role change re-triggers the walkthrough" do
    member = Golfer.create!(account: account("paulie"), club: @club, role: :default)
    member.mark_walkthrough_seen!
    assert_not member.reload.walkthrough_pending?

    member.update!(role: :admin)
    assert member.reload.walkthrough_pending?, "a promoted golfer sees the new role's walkthrough"
  end

  test "a non-role update leaves the walkthrough flag alone" do
    member = Golfer.create!(account: account("sil"), club: @club, role: :default, nickname: "Sil")
    member.mark_walkthrough_seen!
    member.update!(nickname: "Silvio")
    assert_not member.reload.walkthrough_pending?
  end
end
