Rails.application.routes.draw do
  devise_for :users, controllers: { omniauth_callbacks: 'users/omniauth_callbacks' }

  resources :posts, except: [:index] do
    resources :comments, only: [:create, :destroy]

    member do
      patch :upvote
      post :recommend
      post :play
    end
  end

  resources :pios, only: [:index, :show, :new, :create, :destroy] do
    member do
      patch :upvote
    end
    collection do
      get :siguiendo
      get :canciones
    end
  end

  resources :users, only: [:edit, :update, :destroy] do
    member do
      post 'follow', to: 'follows#follow'
      post 'unfollow', to: 'follows#unfollow'
    end
  end

  get '/search', to: 'search#index', as: :search
  get '/notificaciones', to: 'notifications#index', as: :notifications
  get '/profile/:id', to: 'users#profile', as: :profile
  get '/profile/:id/pios', to: 'users#pios', as: :profile_pios
  get '/profile/:id/likes', to: 'users#likes', as: :profile_likes
  get '/profile/:id/recomendadas', to: 'users#recommended', as: :profile_recommended
  get '/profile/:id/following', to: 'users#following', as: :following
  get '/profile/:id/followers', to: 'users#followers', as: :followers
  get '/liked_posts', to: 'users#liked_posts', as: :liked_posts

  get '/para_ti', to: 'posts#para_ti', as: :para_ti
  get '/seguidos', to: 'posts#seguidos', as: :seguidos
  get '/tendencias', to: 'posts#tendencias', as: :tendencias

  authenticated :user do
    root to: 'pios#index', as: :authenticated_root
  end

  unauthenticated :user do
    devise_scope :user do
      root to: 'devise/sessions#new'
    end
  end

  # Ruta comodín para capturar todas las rutas no especificadas
  match '*path', to: 'errors#not_found', via: :all,
                 constraints: ->(req) { !req.path.start_with?('/rails/') }
end
