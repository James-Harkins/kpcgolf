module ApplicationCable
  class Channel < ActionCable::Channel::Base
    # Tenant-isolation rule for every future channel (no channels exist yet):
    #   1. Resolve the club the subscription is for, then verify membership with
    #      `current_account.golfers.find_by(club: club)`; reject when it's nil.
    #   2. Build every stream name from that club (e.g. "club:#{club.id}:budget"), never
    #      a bare global name, or one club's broadcasts leak to another.
    # current_account is set by Connection, so an unauthenticated socket never gets here.
  end
end
