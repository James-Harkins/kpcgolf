require "test_helper"

class ApplicationHelperTest < ActionView::TestCase
  test "money renders whole dollars clean and shows cents only when present" do
    assert_equal "$1,250", money(1250)
    assert_equal "$900", money(BigDecimal("900.00"))
    assert_equal "$49.99", money(BigDecimal("49.99"))
    assert_equal "$0.50", money(BigDecimal("0.5"))
    assert_equal "$33.40", money(BigDecimal("33.4")), "keeps a trailing cent zero, not $33.4"
  end

  test "ledger always renders two decimals for the admin finance views" do
    assert_equal "$1,250.00", ledger(1250)
    assert_equal "$15,573.00", ledger(BigDecimal("15573"))
    assert_equal "$528.25", ledger(BigDecimal("528.25"))
    assert_equal "$0.00", ledger(0)
  end
end
