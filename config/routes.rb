Rails.application.routes.draw do
  # AUTH STARTS
  mount_devise_token_auth_for 'User', at: 'auth', controllers: {
    confirmations: 'devise_overrides/confirmations',
    passwords: 'devise_overrides/passwords',
    sessions: 'devise_overrides/sessions',
    token_validations: 'devise_overrides/token_validations',
    omniauth_callbacks: 'devise_overrides/omniauth_callbacks'
  }, via: [:get, :post]

  post 'resend_confirmation', to: 'auth/resend_confirmations#create'

  ## renders the frontend paths only if its not an api only server
  if ActiveModel::Type::Boolean.new.cast(ENV.fetch('CW_API_ONLY_SERVER', false))
    root to: 'api#index'
  else
    root to: 'dashboard#index'

    get '/app', to: 'dashboard#index'
    get '/app/*params', to: 'dashboard#index'
    get '/app/accounts/:account_id/settings/inboxes/new/twitter', to: 'dashboard#index', as: 'app_new_twitter_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/microsoft', to: 'dashboard#index', as: 'app_new_microsoft_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/instagram', to: 'dashboard#index', as: 'app_new_instagram_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/tiktok', to: 'dashboard#index', as: 'app_new_tiktok_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_twitter_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_email_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_instagram_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_tiktok_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_instagram_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_tiktok_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_email_inbox_settings'
    get '/app/accounts/:account_id/onboarding/inbox-setup', to: 'dashboard#index', as: 'app_onboarding_inbox_setup'

    resource :widget, only: [:show]
    namespace :survey do
      resources :responses, only: [:show]
    end
    resource :slack_uploads, only: [:show]
  end

  get '/health', to: 'health#show'
  get '/api', to: 'api#index'
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      # ----------------------------------
      # start of account scoped api routes
      resources :accounts, only: [:create, :show, :update] do
        member do
          post :update_active_at
          get :cache_keys
        end

        scope module: :accounts do
          namespace :actions do
            resource :contact_merge, only: [:create]
          end
          resource :bulk_actions, only: [:create]
          resource :onboarding, only: [:update] do
            get :help_center_generation
          end
          resources :agents, only: [:index, :create, :update, :destroy] do
            post :bulk_create, on: :collection
          end
          namespace :captain do
            resource :preferences, only: [:show, :update]
            resources :assistants do
              member do
                post :playground
                get :metrics
                get :faq_stats
                get :summary
                get :drilldown
              end
              resource :stats, only: [], controller: :assistant_stats do
                get :overview
                get :overview_summary
                get :resolution_flow
                get :resolution_trend
              end
              collection do
                get :tools
              end
              resources :inboxes, only: [:index, :create, :destroy], param: :inbox_id
              resources :scenarios
            end
            resources :agent_sessions, only: [:show]
            resources :assistant_responses do
              get :drilldown, on: :member
            end
            resources :faq_suggestions, only: [:index, :show, :update] do
              post :approve, on: :member
              post :dismiss, on: :member
            end
            resources :message_reports, only: [:create]
            resources :bulk_actions, only: [:create]
            resources :copilot_threads, only: [:index, :create] do
              resources :copilot_messages, only: [:index, :create]
            end
            resources :custom_tools do
              post :test, on: :collection
            end
            resources :documents, only: [:index, :show, :create, :destroy] do
              post :sync, on: :member
              get :drilldown, on: :member
            end
            resource :tasks, only: [], controller: 'tasks' do
              post :rewrite
              post :summarize
              post :reply_suggestion
              post :label_suggestion
              post :follow_up
            end
          end
          resource :saml_settings, only: [:show, :create, :update, :destroy]
          resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
            delete :avatar, on: :member
            post :reset_access_token, on: :member
            post :reset_secret, on: :member
          end
          resources :contact_inboxes, only: [] do
            collection do
              post :filter
            end
          end
          resources :assignable_agents, only: [:index]
          resource :audit_logs, only: [:show]
          resources :callbacks, only: [] do
            collection do
              post :register_facebook_page
              get :register_facebook_page
              post :facebook_pages
              post :reauthorize_page
            end
          end
          resources :canned_responses, only: [:index, :create, :update, :destroy]
          resources :automation_rules, only: [:index, :create, :show, :update, :destroy] do
            post :clone
          end
          resources :macros, only: [:index, :create, :show, :update, :destroy] do
            post :execute, on: :member
          end
          resources :sla_policies, only: [:index, :create, :show, :update, :destroy]
          resources :custom_roles, only: [:index, :create, :show, :update, :destroy]
          resources :agent_capacity_policies, only: [:index, :create, :show, :update, :destroy] do
            scope module: :agent_capacity_policies do
              resources :users, only: [:index, :create, :destroy]
              resources :inbox_limits, only: [:create, :update, :destroy]
            end
          end
          resources :campaigns, only: [:index, :create, :show, :update, :destroy] do
            if ChatwootApp.enterprise?
              get 'analytics/metrics', to: 'campaigns/analytics#metrics'
              get 'analytics/contacts', to: 'campaigns/analytics#contacts'
            end
          end
          resources :dashboard_apps, only: [:index, :show, :create, :update, :destroy]
          namespace :channels do
            resource :twilio_channel, only: [:create]
          end
          resources :conversations, only: [:index, :create, :show, :update, :destroy] do
            collection do
              get :meta
              get :search
              get :unread_counts, to: 'conversations/unread_counts#index'
              post :filter
            end
            scope module: :conversations do
              resources :messages, only: [:index, :create, :destroy, :update] do
                member do
                  post :translate
                  post :retry
                end
              end
              resource :contact_info_request, only: [:create]
              resources :assignments, only: [:create]
              resources :labels, only: [:create, :index]
              resource :participants, only: [:show, :create, :update, :destroy]
              resource :direct_uploads, only: [:create]
              resource :draft_messages, only: [:show, :update, :destroy]
            end
            member do
              post :mute
              post :unmute
              post :transcript
              post :toggle_status
              post :toggle_priority
              post :toggle_typing_status
              post :update_last_seen
              post :unread
              post :custom_attributes
              post :destroy_custom_attributes
              get :attachments
              get :inbox_assistant
              get :reporting_events if ChatwootApp.enterprise?
            end
          end

          resources :search, only: [:index] do
            collection do
              get :conversations
              get :messages
              get :contacts
              get :articles
            end
          end

          resources :companies, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :search
            end
            member do
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :companies do
              resources :contacts, only: [:index, :create, :destroy] do
                collection do
                  get :search
                end
              end
              resources :conversations, only: [:index]
              resources :notes, only: [:index]
            end
          end
          resources :contacts, only: [:index, :show, :update, :create, :destroy] do
            collection do
              get :active
              get :search
              post :filter
              post :import
              post :export
            end
            member do
              get :contactable_inboxes
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :contacts do
              resources :conversations, only: [:index]
              resources :contact_inboxes, only: [:create]
              resources :labels, only: [:create, :index]
              resources :notes
              get :attachments, to: 'attachments#index'
              post :call, on: :member, to: 'calls#create' if ChatwootApp.enterprise?
            end
          end
          resources :data_imports, only: [:index, :show, :create] do
            collection do
              post :validate_source
            end
            member do
              post :start
              post :retry, action: :retry_import
              post :abandon
              get :error_logs
              get :skip_logs
            end
          end
          resources :csat_survey_responses, only: [:index] do
            collection do
              get :metrics
              get :download
            end
            member do
              patch :update if ChatwootApp.enterprise?
            end
          end
          resources :applied_slas, only: [:index] do
            collection do
              get :metrics
              get :download
            end
          end
          resources :reporting_events, only: [:index] if ChatwootApp.enterprise?

          if ChatwootApp.enterprise?
            resources :calls, only: [:index]
            resources :whatsapp_calls, only: [:show] do
              member do
                post :accept
                post :reject
                post :terminate
                post :upload_recording
              end
              collection do
                post :initiate
              end
            end
          end

          resources :custom_attribute_definitions, only: [:index, :show, :create, :update, :destroy]
          resources :custom_filters, only: [:index, :show, :create, :update, :destroy]
          resource :branded_email_layout, only: [:show, :update]
          resources :inboxes, only: [:index, :show, :create, :update, :destroy] do
            get :assignable_agents, on: :member
            get :campaigns, on: :member
            get :agent_bot, on: :member
            get :message_templates, on: :member
            post :set_agent_bot, on: :member
            delete :avatar, on: :member
            post :sync_templates, on: :member
            put :whatsapp_business_management_token, on: :member
            get :health, on: :member
            post :register_webhook, on: :member
            post :reset_secret, on: :member
            post :rotate_hmac_token, on: :member
            if ChatwootApp.enterprise?
              resource :conference, only: %i[create destroy], controller: 'conference' do
                get :token, on: :member
              end
              post :enable_whatsapp_calling, on: :member
              post :disable_whatsapp_calling, on: :member
              post :set_inbound_calls, on: :member
              post :set_call_recording, on: :member
            end

            resource :csat_template, only: [:show, :create], controller: 'inbox_csat_templates' do
              post :analyze, on: :collection
            end
          end

          resources :inbox_members, only: [:create, :show], param: :inbox_id do
            collection do
              delete :destroy
              patch :update
            end
          end
          resources :labels, only: [:index, :show, :create, :update, :destroy]

          resources :notifications, only: [:index, :update, :destroy] do
            collection do
              post :read_all
              get :unread_count
              post :destroy_all
            end
            member do
              post :snooze
              post :unread
            end
          end
          resource :notification_settings, only: [:show, :update]

          namespace :helic3 do
            resources :tickets, only: [:index, :show, :create, :update, :destroy] do
              member do
                post :assign
              end
              resource :resolucion, only: [:create], controller: 'resoluciones'
              resource :datos, only: [:update], controller: 'datos'
              # ACT-01: seguimiento que registra una persona (titulo + detalle).
              resources :actividades, only: [:create], controller: 'actividades'
              resources :documentos, only: [:index, :create], controller: 'documentos'
              # FMT-04: generar formatos desde el expediente. index = formatos con
              # plantilla activa + items con su sugerido y marcadores vacios;
              # vista_previa = PDF sin guardar; create = genera y deja el documento.
              resources :formatos, only: [:index, :create], controller: 'formatos' do
                post :vista_previa, on: :collection
              end
            end
            resources :garantias, only: [] do
              resources :items, only: [:update], controller: 'garantia_items'
              # GAR-08: anexar/corregir la observacion de una garantia ya cerrada.
              member { patch :observacion }
            end
            resource :catalogos, only: [:show]
            # CIU-04: catálogo DANE (departamentos + municipios activos) para poblar el
            # selector dependiente de ciudad del formulario de PQR.
            resources :municipios, only: [:index]
            # ERP-08/15: en una sola consulta, el cliente y sus facturas+productos para el
            # wizard de PQR manual. El constraint deja pasar cedulas con puntos/guiones.
            get 'erp/clientes/:cedula', to: 'erp_clientes#show', constraints: { cedula: %r{[^/]+} }
            # H3A-03: catalogo fijo de herramientas + reglas duras (solo lectura),
            # para que el panel de Agentes IA no duplique lo que vive en codigo.
            # Va ANTES del resources :agentes para que 'catalogo' no lo capture #show.
            get 'agentes/catalogo', to: 'agentes#catalogo'
            # H3A-05: CRUD de agentes del panel (solo administrador). toggle prende/apaga.
            resources :agentes, only: [:index, :show, :create, :update, :destroy] do
              member { patch :toggle }
            end
            # H3A-15: estado en vivo por conversación (solo administrador).
            get 'estado-en-vivo', to: 'estado_en_vivo#index'
            post 'estado-en-vivo/:conversation_id/intervenir', to: 'estado_en_vivo#intervenir'
            # Bandeja de PQR (BAN-01): indice de solo lectura, filtrado y paginado
            # en servidor. Endpoint propio para no cambiar la forma de la respuesta
            # que el panel de conversacion ya consume por tickets#index.
            get 'pqr', to: 'pqr#index'
            # Cola de decisiones (DEC-01): expedientes con una propuesta del agente
            # esperando aprobacion humana (scope con_decision_pendiente de RES-01).
            get 'pqr/decisiones', to: 'pqr#decisiones'
            # Contadores livianos del rail (VIS-05): solo dos numeros con COUNT, sin
            # traer registros ni pisar el estado de la bandeja.
            get 'pqr/contadores', to: 'pqr#contadores'
            # Exportar (BAN-04): la vista actual de la bandeja en CSV, sin paginar.
            get 'pqr/exportar', to: 'pqr#exportar'
            # Opciones y conteos de cada filtro de la bandeja (BAN-07).
            get 'pqr/filtros', to: 'pqr#filtros'
            # Indicadores (IND-01/IND-02): lo que hoy se consulta en el Dash CX externo,
            # calculado con las tablas propias del modulo. Una ruta por pestana.
            get 'indicadores/garantias', to: 'indicadores#garantias'
            # Detalle de clientes y casos (mockup v12): paginado, se pide aparte
            # de la ruta de arriba para no recalcular los agregados en cada pagina.
            get 'indicadores/garantias/casos', to: 'indicadores#garantias_casos'
            # IND-24: las garantias de un producto, una por una (modal "Detalle: {producto}").
            get 'indicadores/garantias/producto', to: 'indicadores#garantias_producto'
            get 'indicadores/pqr', to: 'indicadores#pqr'
            get 'indicadores/todas', to: 'indicadores#todas'
            get 'indicadores/devoluciones', to: 'indicadores#devoluciones'
            get 'indicadores/devoluciones/casos', to: 'indicadores#devoluciones_casos'
            # Descarga a Excel (IND-05): la misma tabla, con los mismos filtros,
            # en CSV. Accion propia (no format: :csv sobre la de arriba) para no
            # mezclar la respuesta jbuilder con el armado de filas del CSV.
            # Segmento propio ('.../csv', no '....csv'): un sufijo .csv choca con
            # el (.:format) implicito de la ruta de arriba y nunca llega aqui.
            get 'indicadores/garantias/csv', to: 'indicadores#garantias_csv'
            get 'indicadores/pqr/csv', to: 'indicadores#pqr_csv'
            get 'indicadores/devoluciones/csv', to: 'indicadores#devoluciones_csv'
            # Carga de Datos (IND-03, parcial): solo administradores.
            get    'cargas',     to: 'cargas#index'
            post   'cargas',     to: 'cargas#create'
            post   'cargas/validar', to: 'cargas#validar'
            delete 'cargas/:id', to: 'cargas#destroy'
            # Administracion de catalogos y parametros (ADM-01): lectura para
            # agentes, escritura solo administradores. El :tipo elige el catalogo.
            namespace :admin do
              get    'catalogos/:tipo',     to: 'catalogos#index'
              post   'catalogos/:tipo',     to: 'catalogos#create'
              patch  'catalogos/:tipo/:id', to: 'catalogos#update'
              delete 'catalogos/:tipo/:id', to: 'catalogos#destroy'
              resources :parametros, only: [:index, :update]

              # FMT-02: formatos (lectura abierta a agentes) y plantillas versionadas
              # (escritura solo administradores). marcadores va antes de cualquier :id.
              get    'formatos',                        to: 'formatos#index'
              get    'formatos/marcadores',             to: 'formatos#marcadores'
              post   'formatos/:formato_id/plantillas', to: 'plantillas#create'
              get    'plantillas/:id/vista_previa',     to: 'plantillas#vista_previa'
              get    'plantillas/:id/original',         to: 'plantillas#original'
              post   'plantillas/:id/activar',          to: 'plantillas#activar'
              delete 'plantillas/:id',                  to: 'plantillas#destroy'

              # COR-04: plantillas de correo (una por proceso + la de cierre).
              # create es para un disparador sin plantilla todavia (p. ej.
              # garantia_negada, D2).
              resources :plantillas_correo, only: %i[index create update destroy]
              post 'plantillas_correo/:id/vista_previa', to: 'plantillas_correo#vista_previa'
              post 'plantillas_correo/:id/prueba',       to: 'plantillas_correo#prueba'
            end
          end

          resources :teams do
            resources :team_members, only: [:index, :create] do
              collection do
                delete :destroy
                patch :update
              end
            end
          end

          # Assignment V2 Routes
          resources :assignment_policies do
            resources :inboxes, only: [:index, :create, :destroy], module: :assignment_policies
          end

          resources :inboxes, only: [] do
            resource :assignment_policy, only: [:show, :create, :destroy], module: :inboxes
          end

          namespace :twitter do
            resource :authorization, only: [:create]
          end

          namespace :microsoft do
            resource :authorization, only: [:create]
          end

          namespace :google do
            resource :authorization, only: [:create]
          end

          namespace :instagram do
            resource :authorization, only: [:create]
          end

          namespace :tiktok do
            resource :authorization, only: [:create]
          end

          namespace :notion do
            resource :authorization, only: [:create]
          end

          namespace :whatsapp do
            resource :authorization, only: [:create]
            resource :access_request, only: [:create] if ChatwootApp.enterprise?
            post 'manual/preview', to: 'manual_setup#preview'
            post 'manual/connect', to: 'manual_setup#connect'
            get 'manual/:inbox_id/webhook_status', to: 'manual_setup#webhook_status'
            post 'manual/:inbox_id/setup_webhook', to: 'manual_setup#setup_webhook'
          end

          resources :webhooks, only: [:index, :create, :update, :destroy]
          namespace :integrations do
            resources :apps, only: [:index, :show]
            resources :hooks, only: [:show, :create, :update, :destroy] do
              member do
                post :process_event
              end
            end
            resource :slack, only: [:create, :update, :destroy], controller: 'slack' do
              member do
                get :list_all_channels
              end
            end
            resource :dyte, controller: 'dyte', only: [] do
              collection do
                post :create_a_meeting
                post :add_participant_to_meeting
              end
            end
            resource :shopify, controller: 'shopify', only: [:destroy] do
              collection do
                post :auth
                get :orders
              end
            end
            resource :linear, controller: 'linear', only: [] do
              collection do
                delete :destroy
                get :teams
                get :team_entities
                post :create_issue
                post :link_issue
                post :unlink_issue
                get :search_issue
                get :linked_issues
              end
            end
            resource :notion, controller: 'notion', only: [] do
              collection do
                delete :destroy
              end
            end
          end
          resources :portals do
            member do
              patch :archive
              delete :logo
              post :send_instructions
              get :ssl_status
            end
            resources :categories do
              post :reorder, on: :collection
            end
            namespace :articles do
              resource :bulk_actions, only: [] do
                post :translate
                patch :update_status
                patch :update_category
                delete :delete_articles
              end
            end
            resources :articles do
              post :reorder, on: :collection
            end
          end

          resources :upload, only: [:create]
        end
      end
      # end of account scoped api routes
      # ----------------------------------

      namespace :integrations do
        resources :webhooks, only: [:create]
      end

      # Frontend API endpoint to trigger SAML authentication flow
      post 'auth/saml_login', to: 'auth#saml_login'

      resource :profile, only: [:show, :update] do
        delete :avatar, on: :collection
        member do
          post :availability
          post :auto_offline
          put :set_active_account
          post :resend_confirmation
          post :reset_access_token
        end

        # MFA routes
        scope module: 'profile' do
          resource :mfa, controller: 'mfa', only: [:show, :create, :destroy] do
            post :verify
            post :backup_codes
          end
          resources :sessions, only: [:index, :destroy]
        end
      end

      resource :notification_subscriptions, only: [:create, :destroy]

      namespace :widget do
        resource :direct_uploads, only: [:create]
        resource :config, only: [:create]
        resources :campaigns, only: [:index]
        resources :events, only: [:create]
        resources :messages, only: [:index, :create, :update]
        resources :conversations, only: [:index, :create] do
          collection do
            post :destroy_custom_attributes
            post :set_custom_attributes
            post :update_last_seen
            post :toggle_typing
            post :transcript
            get  :toggle_status
          end
        end
        resource :contact, only: [:show, :update] do
          collection do
            post :destroy_custom_attributes
            patch :set_user
          end
        end
        resources :inbox_members, only: [:index]
        resources :labels, only: [:create, :destroy]
        namespace :integrations do
          resource :dyte, controller: 'dyte', only: [] do
            collection do
              post :add_participant_to_meeting
            end
          end
        end
      end
    end

    namespace :v2 do
      resources :accounts, only: [:create] do
        scope module: :accounts do
          resources :summary_reports, only: [] do
            collection do
              get :agent
              get :team
              get :inbox
              get :label
              get :channel
            end
          end
          resources :reports, only: [:index] do
            collection do
              get :summary
              get :bot_summary
              get :agents
              get :inboxes
              get :labels
              get :teams
              get :conversations
              get :conversations_summary
              get :conversation_traffic
              get :drilldown
              get :bot_metrics
              get :inbox_label_matrix
              get :first_response_time_distribution
              get :outgoing_messages_count
            end
          end
          resource :year_in_review, only: [:show]
          resources :live_reports, only: [] do
            collection do
              get :conversation_metrics
              get :grouped_conversation_metrics
            end
          end
        end
      end
    end
  end

  if ChatwootApp.enterprise?
    namespace :enterprise, defaults: { format: 'json' } do
      namespace :api do
        namespace :v1 do
          resources :accounts do
            member do
              get :billing_summary
              post :checkout
              post :subscription
              post :select_billing_currency
              get :limits
              post :toggle_deletion
              post :topup_checkout
              get :topup_options
            end
          end
        end
      end

      post 'webhooks/stripe', to: 'webhooks/stripe#process_payload'
      post 'webhooks/firecrawl', to: 'webhooks/firecrawl#process_payload'
    end
  end

  # ----------------------------------------------------------------------
  # Routes for platform APIs
  namespace :platform, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :users, only: [:create, :show, :update, :destroy] do
          member do
            get :login
            post :token
          end
        end
        resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
          delete :avatar, on: :member
        end
        resources :accounts, only: [:index, :create, :show, :update, :destroy] do
          resources :account_users, only: [:index, :create] do
            collection do
              delete :destroy
            end
          end
          resources :email_channel_migrations, only: [:create]
        end
      end
    end
  end

  # ----------------------------------------------------------------------
  # Routes for inbox APIs Exposed to contacts
  namespace :public, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :inboxes do
          scope module: :inboxes do
            resources :contacts, only: [:create, :show, :update] do
              resources :conversations, only: [:index, :create, :show] do
                member do
                  post :toggle_status
                  post :toggle_typing
                  post :update_last_seen
                end

                resources :messages, only: [:index, :create, :update]
              end
            end
          end
        end

        resources :csat_survey, only: [:show, :update]
      end
    end
  end

  get 'hc/:slug', to: 'public/api/v1/portals#show'
  get 'hc/:slug/sitemap.xml', to: 'public/api/v1/portals#sitemap'
  get 'hc/:slug/:locale', to: 'public/api/v1/portals#show', as: :public_portal_locale
  get 'hc/:slug/:locale/search', to: 'public/api/v1/portals/search#index', as: :portal_search
  get 'hc/:slug/:locale/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/:locale/categories', to: 'public/api/v1/portals/categories#index'
  get 'hc/:slug/:locale/categories/:category_slug', to: 'public/api/v1/portals/categories#show', as: :public_portal_category
  get 'hc/:slug/:locale/categories/:category_slug/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/articles/:article_slug.png', to: 'public/api/v1/portals/articles#tracking_pixel'
  get 'hc/:slug/articles/:article_slug.md', to: 'public/api/v1/portals/articles#show_markdown', as: :public_portal_article_markdown,
                                            defaults: { format: :md }
  get 'hc/:slug/articles/:article_slug', to: 'public/api/v1/portals/articles#show', as: :public_portal_article

  # ----------------------------------------------------------------------
  # Used in mailer templates
  resource :app, only: [:index] do
    resources :accounts do
      resources :conversations, only: [:show]
    end
  end

  # ----------------------------------------------------------------------
  # Routes for channel integrations
  mount Facebook::Messenger::Server, at: 'bot'
  get 'webhooks/twitter', to: 'api/v1/webhooks#twitter_crc'
  post 'webhooks/twitter', to: 'api/v1/webhooks#twitter_events'
  post 'webhooks/line/:line_channel_id', to: 'webhooks/line#process_payload'
  post 'webhooks/telegram/:bot_token', to: 'webhooks/telegram#process_payload'
  post 'webhooks/sms/:phone_number', to: 'webhooks/sms#process_payload'
  post 'webhooks/helic3', to: 'webhooks/helic3#process_payload'
  # Ruta heredada: n8n y el Agent Bot en producción aún apuntan a /webhooks/only_home.
  # Se mantiene apuntando al controller nuevo hasta migrar esas integraciones; no se elimina
  # todavía para no romper el despliegue.
  post 'webhooks/only_home', to: 'webhooks/helic3#process_payload'
  get 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#verify'
  post 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#process_payload'
  get 'webhooks/instagram', to: 'webhooks/instagram#verify'
  post 'webhooks/instagram', to: 'webhooks/instagram#events'
  post 'webhooks/tiktok', to: 'webhooks/tiktok#events'
  post 'webhooks/shopify', to: 'webhooks/shopify#events'

  namespace :twitter do
    resource :callback, only: [:show]
  end

  namespace :linear do
    resource :callback, only: [:show]
  end

  namespace :shopify do
    resource :callback, only: [:show]
  end

  namespace :twilio do
    resources :callback, only: [:create]
    resources :delivery_status, only: [:create]

    if ChatwootApp.enterprise?
      post 'voice/call/:phone', to: 'voice#call_twiml', as: :voice_call
      post 'voice/status/:phone', to: 'voice#status', as: :voice_status
      post 'voice/conference_status/:phone', to: 'voice#conference_status', as: :voice_conference_status
      post 'voice/recording_status/:phone', to: 'voice#recording_status', as: :voice_recording_status
    end
  end

  get 'microsoft/callback', to: 'microsoft/callbacks#show'
  get 'google/callback', to: 'google/callbacks#show'
  get 'instagram/callback', to: 'instagram/callbacks#show'
  get 'tiktok/callback', to: 'tiktok/callbacks#show'
  get 'notion/callback', to: 'notion/callbacks#show'
  # ----------------------------------------------------------------------
  # Routes for external service verifications
  get '.well-known/assetlinks.json' => 'android_app#assetlinks'
  get '.well-known/apple-app-site-association' => 'apple_app#site_association'
  get '.well-known/microsoft-identity-association.json' => 'microsoft#identity_association'
  get '.well-known/cf-custom-hostname-challenge/:id', to: 'custom_domains#verify'

  # ----------------------------------------------------------------------
  # Internal Monitoring Routes
  require 'sidekiq/web'
  require 'sidekiq/cron/web'

  devise_for :super_admins, path: 'super_admin', controllers: { sessions: 'super_admin/devise/sessions' }
  devise_scope :super_admin do
    get 'super_admin/logout', to: 'super_admin/devise/sessions#destroy'
    namespace :super_admin do
      root to: 'dashboard#index'

      resource :app_config, only: [:show, :create]
      resource :push_diagnostics, only: [:show, :create] do
        post :destroy_subscriptions, on: :collection
      end

      # order of resources affect the order of sidebar navigation in super admin
      resources :accounts, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        post :seed, on: :member
        post :reset_cache, on: :member
      end
      resources :users, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
        post :resend_confirmation, on: :member
      end

      resources :access_tokens, only: [:index, :show]
      resources :installation_configs, only: [:index, :new, :create, :show, :edit, :update]
      resources :agent_bots, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
      end
      resources :platform_apps, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :platform_banners
      resource :instance_status, only: [:show]

      resource :settings, only: [:show] do
        get :refresh, on: :collection
      end

      # resources that doesn't appear in primary navigation in super admin
      resources :account_users, only: [:new, :create, :show, :destroy]
    end
    # MIG-02: la pantalla de migración de garantías de Helic3. Controlador propio
    # (Helic3::SuperAdmin::MigracionesController) porque tiene acciones (subir,
    # simular, confirmar, vaciar), a diferencia de Agentes IA/ERP que solo editan config.
    # Va bajo /helic3-admin (NO /super_admin) para que administrate no la tome como un
    # recurso de su menú; la autenticación la da el controlador, no la ruta.
    scope 'helic3-admin', module: 'helic3/super_admin', as: 'helic3_admin' do
      resources :migraciones, only: %i[index show create destroy] do
        member do
          post :simular
          post :confirmar
          post :revertir
        end
        collection { post :vaciar }
      end
      # CIU-01: catalogo DANE de municipios y departamentos (sin destroy: se
      # desactiva, no se borra).
      resources :municipios, only: %i[index new create edit update] do
        member { post :toggle }
      end
      resources :departamentos, only: %i[index new create edit update] do
        member { post :toggle }
      end
      # CIU-03: normalización de las ciudades ya guardadas en las fichas. index analiza
      # (solo lee), create aplica en Sidekiq, revertir deshace. Sin destroy ni edit.
      resources :normalizaciones, only: %i[index show create] do
        member { post :revertir }
      end
    end
    authenticated :super_admin do
      mount Sidekiq::Web => '/monitoring/sidekiq'
    end
  end

  namespace :installation do
    get 'onboarding', to: 'onboarding#index'
    post 'onboarding', to: 'onboarding#create'
  end

  # ---------------------------------------------------------------------
  # Routes for swagger docs
  get '/swagger/*path', to: 'swagger#respond'
  get '/swagger', to: 'swagger#respond'

  # ----------------------------------------------------------------------
  # Routes for testing
  resources :widget_tests, only: [:index] unless Rails.env.production?
end
