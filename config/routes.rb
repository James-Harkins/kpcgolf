Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  # --- Public apex (kpc.golf) ---
  root "pages#home"
  get "/the-kpc-model", to: "pages#kpc_model", as: :kpc_model

  # --- Platform operator dashboard (James-only, env allowlist; reads across tenants) ---
  namespace :platform do
    root to: "overview#index"
    resources :clubs, only: [ :show ] do
      # Operator-only: grant/remove no-charge comps for any club (the one write surface here).
      resource :unlocks, only: [ :create, :destroy ], controller: "unlocks"
    end
    resources :concierge_inquiries, only: [ :index, :update ]
    # The email-list view: month-over-month growth plus the segmented CSV downloads.
    get "/growth", to: "growth#index", as: :growth
    # Operator-only cross-club broadcast: the one place that deliberately emails golfers across
    # every club (strictly platform-gated by BaseController, like the rest of /platform).
    resource :broadcast, only: [ :new, :create ], controller: "broadcasts"
    get "/export/accounts", to: "exports#accounts", as: :accounts_export
  end

  # Public read-only demo: sign in as the demo club's owner and tour a live, populated club.
  get  "/demo",   to: "demo#show",     as: :demo

  # Start your club (the funnel) + auth
  get  "/start",  to: "clubs#new",     as: :start
  get  "/clubs",  to: "clubs#index",   as: :clubs
  post "/clubs",  to: "clubs#create"
  get  "/login",  to: "sessions#new",  as: :login
  post "/login",  to: "sessions#create"
  delete "/logout", to: "sessions#destroy", as: :logout

  # Set or reset an account password via an emailed token.
  resources :password_resets, only: [ :new, :create, :edit, :update ], param: :token

  # Email confirmation for new self-signups: confirm via the emailed link, or ask for a fresh one.
  get  "/confirm",        to: "confirmations#new",    as: :new_confirmation
  post "/confirm",        to: "confirmations#create", as: :confirmations
  get  "/confirm/:token", to: "confirmations#show",   as: :confirmation

  # Concierge "want us to run it?" inquiry
  get  "/concierge", to: "concierge#new",    as: :concierge
  post "/concierge", to: "concierge#create"

  # Opt out of the weekly bed-availability email (signed link, no login).
  get  "/bed_alerts/opt_out", to: "bed_alert_opt_outs#show",   as: :bed_alert_opt_out
  post "/bed_alerts/opt_out", to: "bed_alert_opt_outs#create"

  # Stripe webhooks (signature-verified, no login): per-trip unlock Checkout completions.
  post "/stripe/webhooks", to: "stripe_webhooks#create", as: :stripe_webhooks

  # --- Club-scoped app (kpc.golf/c/:club_slug) ---
  scope "/c/:club_slug", module: :clubs, as: :club do
    get "/dashboard", to: "dashboards#show", as: :dashboard

    # Mark the first-run walkthrough seen for the current golfer (closed or finished).
    post "/walkthrough/dismiss", to: "walkthroughs#dismiss", as: :walkthrough_dismiss

    # A golfer's own account settings: email/name (global identity) + this club's nickname.
    get   "/account", to: "profiles#edit",   as: :account
    patch "/account", to: "profiles#update"

    # Join the club via invite token, then register for a trip from the dashboard.
    get  "/join", to: "memberships#new",    as: :join
    post "/join", to: "memberships#create"

    resources :courses, except: [ :show ]
    resources :trips, except: [ :index ] do
      member do
        patch :activate
        patch :complete
        patch :settle
        patch :unsettle
      end
      # Each member signs up per trip; a club can have several trips open at once.
      get  "register", to: "registrations#new",    as: :register
      post "register", to: "registrations#create"
      # A golfer downloads their own itinerary (selected rounds + nights) for the trip as .ics.
      get  "calendar", to: "calendars#show",        as: :calendar
      # Per-trip photo gallery: any member views; a registered member uploads; uploader/admin deletes.
      resources :photos, only: [ :index, :create, :destroy ], controller: "photos"
      resources :rounds, except: [ :show ] do
        resource :scores, only: [ :edit, :update ], controller: "scores"
      end
      resources :nights, except: [ :show ]
      resources :houses, except: [ :show ]
      resources :expenses, except: [ :show ]
      get   "bed_assignments",      to: "bed_assignments#index", as: :bed_assignments
      get   "bed_assignments/week", to: "bed_assignments#week",  as: :bed_assignments_week
      patch "bed_assignments",      to: "bed_assignments#update"

      # Tournament (premium :tournament unlock) and the scoreboard.
      get   "tournament",          to: "tournaments#index",          as: :tournament
      post  "tournament/generate", to: "tournaments#generate",       as: :generate_tournament
      post  "tournament/redraw",   to: "tournaments#redraw",         as: :redraw_tournament
      patch "tournament/captains", to: "tournaments#update_captains", as: :tournament_captains
      post  "tournament/auto_captains", to: "tournaments#auto_captains", as: :auto_captains_tournament
      patch "tournament/assignments/:id", to: "tournament_assignments#update", as: :tournament_assignment
      patch "tournament/results/:round_id", to: "tournament_matchup_results#update", as: :tournament_matchup_result
      get   "scoreboard",          to: "scoreboards#index",          as: :scoreboard

      # Premium per-trip unlock: the upsell page, the Stripe-checkout seam (placeholder
      # until step 4), and the comp path that unlocks at no charge while billing is off.
      get  "unlock/:feature",          to: "unlocks#show",     as: :unlock
      post "unlock/:feature/checkout", to: "unlocks#checkout", as: :unlock_checkout
      post "unlock/:feature/comp",     to: "unlocks#comp",     as: :unlock_comp
    end

    # Admin broadcast: compose a Markdown message to every golfer in this club.
    resources :announcements, only: [ :new, :create ]

    get "/finances", to: "finances#index", as: :finances
    get "/attendance", to: "attendance#index", as: :attendance
    get "/previous_trips", to: "previous_trips#index", as: :previous_trips

    resources :golfer_trips, only: [ :destroy, :edit, :update ] do
      member do
        patch :mark_paid
        patch :adjust
        # A golfer pays their own balance by card (Stripe Connect direct charge).
        post :pay_by_card, to: "card_payments#create", as: :card_payment
      end
      resources :payments, only: [ :create, :update, :destroy ]
    end

    # Owner-only club administration.
    get   "/settings",        to: "settings#show",   as: :settings
    patch "/settings",        to: "settings#update"
    post  "/settings/invite", to: "settings#regenerate_invite", as: :regenerate_invite
    # Stripe Connect onboarding for the club (owner-only), to accept card payments.
    post   "/settings/stripe/connect", to: "stripe_accounts#create",            as: :connect_stripe
    get    "/settings/stripe/refresh", to: "stripe_accounts#refresh",           as: :refresh_stripe
    get    "/settings/stripe/return",  to: "stripe_accounts#return_from_stripe", as: :stripe_return
    delete "/settings/stripe",         to: "stripe_accounts#disconnect",        as: :disconnect_stripe
    # The club roster (all members, with owner-only role + profile management).
    resources :members, only: [ :index, :new, :create, :edit, :update, :destroy ], path: "roster" do
      member do
        patch :role
        # A golfer's multi-year career page. Own is viewable by any role; anyone else's is
        # admin/owner-only, matching the roster (members#index is admin-only).
        get :career, to: "careers#show"
      end
    end
  end
end
