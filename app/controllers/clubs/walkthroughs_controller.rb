module Clubs
  # Records that the current golfer has seen (or closed) their first-run walkthrough, so it
  # stops auto-opening. The "Show me around" link can still replay it client-side.
  class WalkthroughsController < BaseController
    def dismiss
      current_golfer.mark_walkthrough_seen!
      head :no_content
    end
  end
end
