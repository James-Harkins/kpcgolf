module Platform
  # The operator's platform-wide broadcast: the one surface that deliberately emails golfers
  # across every club, so it sits behind the same hard platform gate as the rest of /platform
  # (BaseController => 404 for anyone not on the allowlist). Recipients are resolved and deduped
  # by PlatformBroadcast (by person, .real-scoped, individual ids honored only when that audience
  # is active, "everyone" confirmation-gated); the send fans out through PlatformBroadcastJob.
  class BroadcastsController < BaseController
    before_action :load_form_data

    def new
      @broadcast = PlatformBroadcast.new(audience: "everyone")
    end

    def create
      @broadcast = PlatformBroadcast.new(broadcast_params)

      unless @broadcast.valid?
        flash.now[:alert] = @broadcast.errors.full_messages.to_sentence
        return render :new, status: :unprocessable_entity
      end

      recipient_ids = @broadcast.recipient_ids
      if recipient_ids.empty?
        flash.now[:alert] = "No one matches that audience yet."
        return render :new, status: :unprocessable_entity
      end

      PlatformBroadcastJob.perform_later(recipient_ids, @broadcast.subject, @broadcast.body)
      redirect_to platform_root_path, notice: broadcast_notice(recipient_ids.size)
    end

    private

    # The compose form's options: every real club for the per-club audience, and every real
    # person (deduped Account) for the individual-golfer picker. Both .real-scoped.
    def load_form_data
      @clubs = Club.real.order(:name)
      @people = Account.in_real_clubs.order(:first_name, :last_name).to_a
    end

    def broadcast_params
      params.permit(:audience, :subject, :body, :club_id, :confirm_everyone, individual_ids: [])
    end

    def broadcast_notice(count)
      "Your broadcast is on its way to #{count} #{'golfer'.pluralize(count)}."
    end
  end
end
