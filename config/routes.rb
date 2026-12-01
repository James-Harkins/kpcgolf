Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  # --- Public apex (kpc.golf) ---
  root "pages#home"
  get "/the-kpc-model", to: "pages#kpc_model", as: :kpc_model

  # Start your club (the funnel) + auth
  get  "/start",  to: "clubs#new",     as: :start
  post "/clubs",  to: "clubs#create",  as: :clubs
  get  "/login",  to: "sessions#new",  as: :login
  post "/login",  to: "sessions#create"
  delete "/logout", to: "sessions#destroy", as: :logout

  # Concierge "want us to run it?" inquiry
  get  "/concierge", to: "concierge#new",    as: :concierge
  post "/concierge", to: "concierge#create"

  # --- Club-scoped app (kpc.golf/c/:club_slug) ---
  scope "/c/:club_slug", module: :clubs, as: :club do
    get "/dashboard", to: "dashboards#show", as: :dashboard

    resources :courses, except: [ :show ]
    resources :trips do
      member { patch :activate }
      resources :rounds, except: [ :show ]
      resources :nights, except: [ :show ]
    end
    # Registration, payments, finances, settings, members land here next.
  end
end
