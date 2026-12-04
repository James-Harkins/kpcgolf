require "test_helper"

class RoundTest < ActiveSupport::TestCase
  setup do
    @trip = Club.create!(name: "Crew").trips.create!(name: "2026")
  end

  test "an a-la-carte round forces its cost to zero even if one is entered" do
    round = @trip.rounds.create!(cost: 120, a_la_carte: true)
    assert_equal 0, round.cost
  end

  test "a normal round keeps its cost" do
    round = @trip.rounds.create!(cost: 120)
    assert_equal 120, round.cost
  end
end
