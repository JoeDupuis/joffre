Rails.application.routes.draw do
  root "dashboard#index"

  resource :session do
    get :password
  end
  resource :sign_in_request, only: %i[show create update]
  resource :email_change, path: "email-change", only: %i[show create]
  resource :passkey_session, only: %i[create destroy] do
    post :options
  end
  resources :passkeys, only: %i[new create destroy] do
    post :options, on: :collection
  end
  resource :sign_in_link, only: %i[new create show]
  resource :arrival, only: :show
  resource :sign_in, path: "sign-in", only: %i[show create]
  get "registration/new", to: redirect("/session/new")
  resource :locale, only: :update
  resource :browser_session, only: :show
  resources :error_reports, only: %i[index show destroy]
  resources :player_comments, only: :index do
    resources :replies, only: :create, controller: "comment_replies"
    resource :screenshot, only: :show
  end
  resource :acknowledgement, only: :create
  resource :error_key, only: %i[create destroy]
  resources :glitches, only: :create
  resources :traces, only: :create
  resource :problem, only: %i[new create]
  resource :account, only: [ :edit, :update ]
  resource :account_deletion, path: "account/deletion", only: %i[new create show destroy]
  get "privacy" => "pages#privacy"
  get "terms" => "pages#terms"
  get "changelog" => "pages#changelog"
  resource :settings, only: :show
  resource :word_filter, only: :update
  resource :early_notice, only: :destroy
  resource :iphone_invitation, only: :destroy
  resources :people, only: :show do
    scope module: :people do
      resource :mute, only: %i[create destroy]
      resource :block, only: %i[create destroy]
      resources :reports, only: %i[new create]
    end
  end
  resources :players, only: :index
  resource :player_selection, only: %i[create destroy]
  resources :groups, only: %i[index create update destroy]
  resources :player_reports, only: %i[index update]
  resources :suspensions, only: %i[create destroy]
  resources :features, only: %i[index update], param: :name do
    resources :groups, only: %i[create destroy], module: :features
  end
  resource :android_test, path: "android", only: %i[new create]
  get "android", to: redirect("/android/new")
  resource :android_visit, only: %i[create destroy]
  resources :android_testers, only: %i[index update]
  post "android_testers/:token/added" => "android_additions#create", as: :android_addition
  resource :suspended_account, path: "suspended", only: :show
  resource :photo, only: %i[create destroy]
  get "photos/:key" => "photos#show", as: :player_photo
  resource :push_subscription, only: %i[create destroy]
  resources :passwords, param: :token
  resources :games, only: [ :index, :new, :create, :show, :update, :destroy ] do
    scope module: :games do
      resources :bids, only: [ :create ]
      resources :plays, only: [ :create ]
      resources :moves, only: [ :index ]
      resource :sighting, only: [ :create ]
      resources :messages, only: [ :index, :create ]
      resource :message_reading, only: [ :create ]
      resource :call, only: [ :show ]
      resource :return, only: [ :create ]
      resource :end_vote, only: [ :create, :destroy ]
      resource :stand_in_vote, only: [ :create, :destroy ]
      resource :bot_proposal, only: [ :create, :update ]
      resource :rematch, only: [ :create ]
      resource :hiding, only: [ :create ]
      resources :replacements, only: [ :create ]
      resources :invitations, only: [ :new, :create, :update, :destroy ]
      resources :bots, only: [ :create ]
    end
  end

  namespace :games do
    resources :players
  end
  get "join/:game_code" => "games/players#new", as: :join_game
  get "join/friend/:token" => "friend_links#show", as: :join_friend
  resource :friend_link, only: :update
  resources :public_seats, only: %i[new create]
  resources :friendships, only: [ :index, :create, :update, :destroy ]

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  if Rails.env.development? || Rails.env.test?
    post "dev/switch_user" => "dev#switch_user", as: :dev_switch_user
    namespace :dev do
      resources :views, only: [ :index, :show ], param: :name
    end
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
  get ".well-known/apple-app-site-association", to: "iphone_links#show", format: false, defaults: { format: :json }
  get ".well-known/assetlinks", to: "android_links#show", format: :json, constraints: { format: :json }

  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
