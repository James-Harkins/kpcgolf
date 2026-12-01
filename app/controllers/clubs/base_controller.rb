module Clubs
  # Base for every club-scoped controller: pulls in the tenant-isolation seam so
  # current_club/current_golfer resolution and the role filters apply everywhere.
  class BaseController < ApplicationController
    include ClubScoped
  end
end
