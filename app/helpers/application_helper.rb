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
