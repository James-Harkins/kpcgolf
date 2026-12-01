class TournamentAssignment < ApplicationRecord
  belongs_to :trip
  belongs_to :golfer
  belongs_to :round

  validates :team, inclusion: { in: %w[A B] }
  validates :matchup_group, presence: true
  validates :golfer_id, uniqueness: { scope: [ :trip_id, :round_id ] }

  # --- Team-generation algorithm (ported from ~/kpc, re-rooted on club scope) ---
  #
  # Rank participants by average score (ascending; lower is better), decompose into
  # groups of 4 with tail handling for every N mod 4 case, and within each group of 4
  # Team A takes positions 0 and 3 (best + worst) while B takes the middle two. This
  # keeps rank sums equal within every foursome.

  TEAM_A_POSITIONS = {
    4 => [ 0, 3 ],
    3 => [ 0, 2 ],
    2 => [ 0 ]
  }.freeze

  MATCH_TYPE = { 4 => "2v2", 3 => "2v1", 2 => "1v1" }.freeze

  def self.generate_for_trip(trip)
    tournament_rounds = trip.rounds.tournament
    return if tournament_rounds.empty?

    groups = build_groups(rank_participants(participant_golfer_ids(trip), trip))

    transaction do
      where(trip_id: trip.id).destroy_all
      tournament_rounds.each do |round|
        apply_groups(groups, trip, round, trip.captain_a_id, trip.captain_b_id)
      end
    end
  end

  def self.generate_for_round(round, trip)
    groups = build_groups(rank_participants(participant_golfer_ids(trip), trip))

    transaction do
      where(trip_id: trip.id, round_id: round.id).destroy_all
      apply_groups(groups, trip, round, trip.captain_a_id, trip.captain_b_id)
    end
  end

  def self.apply_groups(groups, trip, round, captain_a_id = nil, captain_b_id = nil)
    assignments = []
    groups.each_with_index do |group, idx|
      a_positions = TEAM_A_POSITIONS[group.size]
      match_type  = MATCH_TYPE[group.size]

      group.each_with_index do |golfer_id, pos|
        team = a_positions.include?(pos) ? "A" : "B"
        assignments << { golfer_id: golfer_id, team: team,
                         matchup_group: idx + 1, match_type: match_type }
      end
    end

    fix_captain_teams!(assignments, captain_a_id, captain_b_id) if captain_a_id && captain_b_id

    assignments.each do |attrs|
      create!(trip_id: trip.id, round_id: round.id, **attrs)
    end
  end

  def self.build_groups(ranked)
    tail_sizes = { 0 => [], 2 => [ 2 ], 3 => [ 3 ], 1 => [ 3, 2 ] }[ranked.size % 4]
    tail_count = tail_sizes.sum
    body = ranked[0...(ranked.size - tail_count)]
    tail = ranked[(ranked.size - tail_count)..]

    groups = body.each_slice(4).to_a
    tail_sizes.each { |sz| groups << tail.shift(sz) }
    groups
  end

  # Average of this golfer's non-tournament round scores on this trip. Falls back to the
  # most recent prior completed trip IN THE SAME CLUB; nil when there is no history at all
  # (ranked last). The fallback never reaches across clubs.
  def self.average_ranking_score(golfer_id, trip)
    scores = scores_for(golfer_id, trip.rounds.non_tournament.pluck(:id))
    return scores.sum.to_f / scores.size if scores.any?

    prev = most_recent_prior_trip(trip)
    return nil unless prev

    prev_scores = scores_for(golfer_id, prev.rounds.pluck(:id))
    prev_scores.any? ? prev_scores.sum.to_f / prev_scores.size : nil
  end

  def self.scores_for(golfer_id, round_ids)
    GolferRound.where(golfer_id: golfer_id, round_id: round_ids).where.not(score: nil).pluck(:score)
  end

  # The club's most recent completed trip that ended before this one. ends_on is computed,
  # not a column, so the comparison happens in Ruby over the club's (few) trips.
  def self.most_recent_prior_trip(trip)
    trip.club.trips.where(completed: true).where.not(id: trip.id).to_a
        .select { |t| t.ends_on.present? && (trip.ends_on.nil? || t.ends_on < trip.ends_on) }
        .max_by(&:ends_on)
  end

  def self.participant_golfer_ids(trip)
    GolferRound.where(round_id: trip.rounds.tournament.select(:id)).distinct.pluck(:golfer_id)
  end

  def self.rank_participants(golfer_ids, trip)
    golfer_ids.sort_by { |id| average_ranking_score(id, trip) || Float::INFINITY }
  end

  # Guarantee the two designated captains land on opposite teams (A for captain A, B for
  # captain B), swapping a partner when both would otherwise share a side.
  def self.fix_captain_teams!(assignments, captain_a_id, captain_b_id)
    ca = assignments.find { |a| a[:golfer_id] == captain_a_id }
    cb = assignments.find { |a| a[:golfer_id] == captain_b_id }
    return unless ca && cb

    if ca[:team] == "B" && cb[:team] == "A"
      ca[:team] = "A"
      cb[:team] = "B"
    elsif ca[:team] == "A" && cb[:team] == "A"
      partner = assignments.find { |a| a[:team] == "B" && a[:matchup_group] == cb[:matchup_group] } ||
                assignments.find { |a| a[:team] == "B" }
      if partner
        partner[:team] = "A"
        cb[:team] = "B"
      end
    elsif ca[:team] == "B" && cb[:team] == "B"
      partner = assignments.find { |a| a[:team] == "A" && a[:matchup_group] == ca[:matchup_group] } ||
                assignments.find { |a| a[:team] == "A" }
      if partner
        partner[:team] = "B"
        ca[:team] = "A"
      end
    end
  end
end
