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
end
