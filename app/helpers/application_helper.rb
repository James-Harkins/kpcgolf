module ApplicationHelper
  # Whole-dollar currency, e.g. money(1250) => "$1,250".
  def money(amount)
    number_to_currency(amount.to_i, precision: 0)
  end
end
