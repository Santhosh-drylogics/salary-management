Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  get "up/jobs" => "health#jobs"

  namespace :api do
    namespace :v1 do
      resource :session, only: %i[create destroy] do
        delete :all, action: :destroy_all
      end
      resource :me, only: :show, controller: :me
      get "reference/indian_states", to: "reference#indian_states"
      resource :dashboard, only: :show, controller: :dashboard

      resources :employees do
        collection { get :export }
        member do
          get :breakdown
          get "breakdown/preview", action: :breakdown_preview, as: :breakdown_preview
        end
        resources :compensations, only: %i[index create]
        resources :tax_declarations, only: %i[index update]
      end
      resources :compensations, only: %i[show update destroy] do
        member do
          post :approve
          get :breakdown
        end
      end

      resources :salary_components
      resources :salary_structures do
        collection { post :preview }
      end
      resources :statutory_rule_sets do
        collection { get :schema }
        member { post :activate }
      end

      resources :payroll_runs, only: %i[index show create destroy] do
        member do
          post :compute
          post :approve
          get :summary
          post :reconciliation
        end
        resources :entries, controller: :payroll_entries, only: :index
        resources :inputs, controller: :payroll_inputs, only: %i[index update]
      end
      resources :payroll_entries, only: :show do
        member { get :payslip }
      end

      resources :exports, only: %i[index show create destroy] do
        member { get :download }
      end
      resources :imports, only: :create do
        collection { get :template }
      end

      resources :departments
      resources :designations
      resources :audit_logs, only: :index
      resources :users do
        member do
          put :roles
          put :access_scopes
        end
      end
      resources :roles, only: %i[index show update]
    end
  end
end
