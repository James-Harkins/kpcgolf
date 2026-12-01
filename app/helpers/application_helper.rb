module ApplicationHelper
  # Whole-dollar currency, e.g. money(1250) => "$1,250".
  def money(amount)
    number_to_currency(amount.to_i, precision: 0)
  end

  # Text color for a bed-priority tier: owner/admin, met on time, met late, not met.
  def tier_class(tier)
    { 0 => "text-stone-500 font-semibold", 1 => "text-emerald-700 font-semibold",
      2 => "text-amber-600 font-semibold", 3 => "text-red-600 font-semibold" }.fetch(tier, "text-stone-700")
  end
end
