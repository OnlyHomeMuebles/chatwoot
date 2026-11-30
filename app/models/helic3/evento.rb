# EVT-01: un evento de la bitacora del expediente. Guarda que paso, quien lo
# hizo, cuando y desde donde. El modelo solo persiste; quien decide QUE se
# registra son los servicios de dominio (Radicar, Resolver, AbrirGarantia...),
# que llaman a `registrar!` en sus puntos de transicion.
# == Schema Information
#
# Table name: helic3_eventos
#
#  id          :bigint           not null, primary key
#  origen      :string           not null
#  payload     :jsonb            not null
#  tipo        :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  account_id  :bigint           not null
#  actor_id    :bigint
#  garantia_id :bigint
#  ticket_id   :bigint           not null
#
# Indexes
#
#  idx_h3_eventos_account   (account_id)
#  idx_h3_eventos_actor     (actor_id)
#  idx_h3_eventos_garantia  (garantia_id)
#  idx_h3_eventos_ticket    (ticket_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (actor_id => users.id) ON DELETE => nullify
#  fk_rails_...  (garantia_id => helic3_garantias.id)
#  fk_rails_...  (ticket_id => helic3_tickets.id)
#
class Helic3::Evento < ApplicationRecord
  # "evento" pluraliza mal con el inflector (eventoes); tabla explicita, igual
  # que Garantia y TicketDato con la regla latina.
  self.table_name = 'helic3_eventos'

  # lista cerrada de transiciones: son eventos del dominio, no valores de
  # catalogo que Karen edite, por eso viven en codigo.
  TIPOS = %w[radicada clasificada resultado_propuesto resultado_aplicado
             garantia_abierta proceso_avanzado respondida evidencia_adjuntada
             formato_generado etapa_cambiada garantia_finalizada correo_enviado correo_no_enviado].freeze
  ORIGENES = %w[humano agente].freeze
  # COR-06 (T3): los cambios de estado que avisan al cliente por correo.
  TIPOS_QUE_NOTIFICAN = %w[respondida etapa_cambiada garantia_abierta proceso_avanzado garantia_finalizada].freeze
  # el cierre espera a que salga antes el correo del proceso del mismo movimiento.
  ESPERA_CORREO_CIERRE = 30.seconds

  belongs_to :account
  belongs_to :ticket, class_name: 'Helic3::Ticket', inverse_of: :eventos
  belongs_to :garantia, class_name: 'Helic3::Garantia', optional: true
  # nulo cuando lo hace el agente: el agente no es un User del sistema
  belongs_to :actor, class_name: 'User', optional: true

  validates :tipo, inclusion: { in: TIPOS }
  validates :origen, inclusion: { in: ORIGENES }

  scope :cronologicos, -> { order(:created_at, :id) }

  # despues del commit de la transaccion mas externa: el job ve el caso ya
  # guardado, y si la transaccion se revierte no sale correo.
  after_create_commit :notificar_cliente, if: -> { TIPOS_QUE_NOTIFICAN.include?(tipo) }

  # unico punto de escritura: la cuenta se deriva del ticket para no repetirla
  # en cada llamador. El actor y la garantia son opcionales. Los parametros son
  # los campos del evento (contrato de la bitacora), por eso se nombran todos.
  # rubocop:disable Metrics/ParameterLists
  def self.registrar!(ticket:, tipo:, origen:, actor: nil, garantia: nil, payload: {})
    # N1 (revision #95): se guarda una instantanea del nombre del actor en el payload.
    # La FK actor_id es on_delete: :nullify, asi que si el User se borra en Chatwoot
    # el actor_id queda en NULL; sin esta instantanea se perderia QUIEN hizo la
    # transicion, que es justo lo que hay que poder sustentar ante la SIC.
    payload = payload.merge(actor_nombre: actor.name) if actor
    create!(account: ticket.account, ticket: ticket, garantia: garantia,
            actor: actor, tipo: tipo, origen: origen.to_s, payload: payload)
  end
  # rubocop:enable Metrics/ParameterLists

  private

  def notificar_cliente
    job = tipo == 'garantia_finalizada' ? Helic3::NotificarClienteJob.set(wait: ESPERA_CORREO_CIERRE) : Helic3::NotificarClienteJob
    job.perform_later(id)
  end
end
