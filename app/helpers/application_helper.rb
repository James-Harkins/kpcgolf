module ApplicationHelper
  # Whole-dollar currency, e.g. money(1250) => "$1,250".
  def money(amount)
    number_to_currency(amount.to_i, precision: 0)
  end

  # Renders a broadcast/announcement body written in Markdown to safe HTML.
  def markdown(text)
    renderer = Redcarpet::Render::HTML.new(escape_html: true)
    Redcarpet::Markdown.new(renderer, autolink: true, hard_wrap: true).render(text.to_s).html_safe
  end

  # Text color for a bed-priority tier: owner/admin, met on time, met late, not met.
  def tier_class(tier)
    { 0 => "text-stone-500 font-semibold", 1 => "text-emerald-700 font-semibold",
      2 => "text-amber-600 font-semibold", 3 => "text-red-600 font-semibold" }.fetch(tier, "text-stone-700")
  end
end
