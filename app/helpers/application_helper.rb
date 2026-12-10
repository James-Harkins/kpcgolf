module ApplicationHelper
  # Currency that shows cents only when the value actually has them: whole dollars render clean
  # (money(1250) => "$1,250") and fractional amounts render to the cent (money(49.99) => "$49.99",
  # money(33.4) => "$33.40"). Cents enter from card payments, deposits, expenses, and the finances
  # split math; everywhere else amounts are whole, so this keeps the clean look without a per-page rule.
  def money(amount)
    value = (amount || 0).to_d
    number_to_currency(value, precision: value == value.truncate ? 0 : 2)
  end

  # Always-two-decimals currency for the admin finance ledger (finances, previous trips, expenses,
  # platform figures), where a consistent column of cents reads better than the adaptive money().
  # Golfer-facing pages (signup, dashboard, itinerary, mailers) stay on money().
  def ledger(amount)
    number_to_currency((amount || 0).to_d, precision: 2)
  end

  PLANNING_FORMAT_LABELS = { "kpc" => "KPC committee", "even_split" => "Even split", "manual" => "Manual" }.freeze

  # A short, readable name for a trip's cost format, e.g. for a badge or a locked-field note.
  def planning_format_label(trip)
    PLANNING_FORMAT_LABELS[trip.planning_format] || "unset"
  end

  # A trip's calendar span for display, e.g. "January 4 - 8, 2027" or "January 4 -
  # February 2, 2027". Falls back to the single day, or "Dates TBD" when unknown.
  def trip_date_range(trip)
    from = trip.start_date
    to = trip.checkout_date
    return "Dates TBD" unless from
    return from.strftime("%B %-d, %Y") if to.nil? || to == from

    if from.year == to.year && from.month == to.month
      "#{from.strftime('%B %-d')} - #{to.strftime('%-d, %Y')}"
    elsif from.year == to.year
      "#{from.strftime('%B %-d')} - #{to.strftime('%B %-d, %Y')}"
    else
      "#{from.strftime('%B %-d, %Y')} - #{to.strftime('%B %-d, %Y')}"
    end
  end

  # Renders a broadcast/announcement body written in Markdown to safe HTML.
  def markdown(text)
    renderer = Redcarpet::Render::HTML.new(escape_html: true)
    Redcarpet::Markdown.new(renderer, autolink: true, hard_wrap: true).render(text.to_s).html_safe
  end

  # Whether a premium feature is locked for this trip right now: only ever true while
  # monetization is ON and the trip hasn't been unlocked. False while monetization is off,
  # so every gated control renders exactly as it did before the paywall.
  def feature_locked?(trip, feature)
    Trip.monetization_enabled? && !trip.unlocked?(feature)
  end

  # A trip-hub control for a gated feature: a normal link when it's available, or a locked
  # "Unlock" affordance leading to the feature's upsell page when it isn't.
  def gated_feature_link(trip, feature, label, path)
    if feature_locked?(trip, feature)
      link_to "🔒 #{label} · Unlock", club_trip_unlock_path(current_club, trip, feature), class: "btn-outline"
    else
      link_to label, path, class: "btn-outline"
    end
  end

  # Text color for a bed-priority tier: owner/admin, met on time, met late, not met.
  def tier_class(tier)
    { 0 => "text-stone-500 font-semibold", 1 => "text-emerald-700 font-semibold",
      2 => "text-amber-600 font-semibold", 3 => "text-red-600 font-semibold" }.fetch(tier, "text-stone-700")
  end
end
