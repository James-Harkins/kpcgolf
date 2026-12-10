require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "money renders currency to the cent" do
    assert_equal "$1,250.00", money(1250)
    assert_equal "$49.99", money(BigDecimal("49.99"))
    assert_equal "$0.50", money(BigDecimal("0.5"))
  end
end
