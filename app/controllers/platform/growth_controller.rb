module Platform
  # The operator's email-list surface: how the captured list has grown month over month
  # (PlatformGrowth) plus the segmented CSV downloads (handled by ExportsController). Read-only
  # and .real-scoped like the rest of /platform; the whole thing sits behind the BaseController
  # 404 gate.
  class GrowthController < BaseController
    def index
      @growth = PlatformGrowth.new
      @buckets = @growth.buckets
    end
  end
end
