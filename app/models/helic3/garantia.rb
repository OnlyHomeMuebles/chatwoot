# El radicado de garantia (GAR-01): cuelga del expediente y agrupa un item
# por producto reportado. Un solo numero, una sola fecha de apertura, un solo
# reloj de 30 dias habiles para todo el radicado; el seguimiento fino vive en
# los items (Helic3::GarantiaItem).
#
# ESTADO DERIVADO (decision de diseno del 27/08): el estado del radicado
# nunca se almacena — se deriva de los items en el momento de preguntarlo.
# Una copia almacenada puede mentir si un item avanza y la copia no se
# refresca; una derivada no tiene como desincronizarse.
# == Schema Information
#
# Table name: helic3_garantias
#
#  id                       :bigint           not null, primary key
#  abierta_at               :datetime         not null
#  cerrada_at               :datetime
#  presupuesto_dias_habiles :integer
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  account_id               :bigint           not null
#  cobertura_ciudad_id      :bigint
#  display_id               :integer          not null
#  ticket_id                :bigint           not null
#
# Indexes
#
#  idx_h3_garantias_account       (account_id)
#  idx_h3_garantias_account_dpid  (account_id,display_id) UNIQUE
#  idx_h3_garantias_cobertura     (cobertura_ciudad_id)
#  idx_h3_garantias_ticket        (ticket_id)
#
# Foreign Keys
#
#  fk_rails_...  (cobertura_ciudad_id => helic3_catalogo_coberturas_ciudad.id)
#  fk_rails_...  (ticket_id => helic3_tickets.id)
#
class Helic3::Garantia < ApplicationRecord
  # plural espanol explicito: la regla latina de Rails para "-ia" (como
  # criteria) dejaria la tabla en singular
  self.table_name = 'helic3_garantias'

  # claves en helic3_catalogo_parametros; ninguna se siembra todavia porque
  # Only Home no ha decidido prefijo ni arranque del consecutivo (atado a la
  # migracion de historico). Sin configurar: sin prefijo y arranca en 1.
  PARAM_PREFIJO = 'radicado_garantia_prefijo'.freeze
  PARAM_INICIO = 'radicado_garantia_inicio'.freeze # lo lee el trigger al crear la secuencia

  belongs_to :account
  belongs_to :ticket, class_name: 'Helic3::Ticket'
  belongs_to :cobertura_ciudad, class_name: 'Helic3::Catalogo::CoberturaCiudad', optional: true
  # GAR-08: quien cerro la garantia con su observacion. Nulo si el User se borra
  # en Chatwoot (FK on_delete: :nullify); el nombre persiste en el evento.
  belongs_to :observacion_cierre_por, class_name: 'User', optional: true
  has_many :items, class_name: 'Helic3::GarantiaItem',
                   inverse_of: :garantia, dependent: :destroy

  validates :account_id, presence: true
  validate :validate_ticket_belongs_to_account

  before_validation :sellar_apertura_y_presupuesto, on: :create
  after_create :load_attributes_created_by_db_triggers

  scope :abiertas, -> { where(cerrada_at: nil) }

  # el numero unico visible al cliente, con el prefijo configurado (si lo hay)
  def numero_radicado
    "#{prefijo_radicado}#{display_id}"
  end

  # El estado visible es el del producto MAS ATRASADO: entre los items que
  # aun no estan en proceso terminal, el de posicion mas baja en el catalogo.
  # Un item todavia sin proceso es el mas atrasado de todos.
  def proceso_visible
    rezagado = items_pendientes.min_by { |item| item.proceso&.posicion || -1 }
    rezagado&.proceso
  end

  # BAN-03: el proceso que la bandeja muestra en la columna Garantia. Mientras
  # haya productos pendientes es el proceso_visible (el mas atrasado); cuando
  # todos resolvieron, es el proceso terminal con el que cerro el ultimo producto
  # (Entrega de producto, Garantia negada, Garantia finalizada...). proceso_visible
  # NO cambia: el reloj del presupuesto sigue leyendo solo los pendientes.
  def proceso_actual
    return proceso_visible if items_pendientes.any?

    items.select(&:resuelto?).max_by { |item| [item.resuelto_at || Time.zone.at(0), item.id.to_i] }&.proceso
  end

  # BAN-03: la misma regla de proceso_actual en SQL, para filtrar y ordenar la
  # bandeja sin cargar los items en memoria. Devuelve el id del proceso de la
  # garantia `tabla` (alias o nombre de la tabla helic3_garantias). Orden: primero
  # los items NO terminales por posicion (un item sin proceso es el mas atrasado
  # y deja el resultado en NULL, igual que proceso_visible); si no queda ninguno,
  # el terminal resuelto mas reciente.
  #
  # El ORDER BY interno NO lleva ASC/DESC/NULLS a proposito: cuando la bandeja
  # ordena con el buscador activo, Rails arma un SELECT DISTINCT y borra esas
  # palabras de TODA la expresion de orden (columns_for_distinct), incluida esta
  # subconsulta, y Postgres la rechaza. Todo va ascendente (nulos al final por
  # defecto); lo "descendente" se logra negando el valor.
  def self.sql_proceso_actual(tabla = table_name)
    terminal = 'COALESCE(h3_pg.es_terminal, FALSE)'
    <<~SQL.squish
      (SELECT h3_gi.proceso_id
         FROM helic3_garantia_items h3_gi
         LEFT JOIN helic3_catalogo_procesos_garantia h3_pg ON h3_pg.id = h3_gi.proceso_id
        WHERE h3_gi.garantia_id = #{tabla}.id
        ORDER BY #{terminal},
                 CASE WHEN #{terminal} THEN NULL ELSE COALESCE(h3_pg.posicion, -1) END,
                 -EXTRACT(EPOCH FROM h3_gi.resuelto_at),
                 CASE WHEN #{terminal} THEN -h3_gi.id END,
                 h3_gi.id
        LIMIT 1)
    SQL
  end

  # Cierra cuando TODOS los productos estan resueltos (proceso es_terminal):
  # ni cuando se resuelve el principal, ni cuando se resuelve el primero.
  def resuelta?
    items.any? && items_pendientes.empty?
  end

  # sella el cierre administrativo; solo si todos los items ya resolvieron
  def cerrar!
    return false unless resuelta?

    update!(cerrada_at: cerrada_at || Time.current)
  end

  # GAR-08: ya cerrada administrativamente (todos los items resolvieron y se sello).
  def cerrada?
    cerrada_at.present?
  end

  # GAR-08: anexa (o corrige) la observacion de cierre con su autor y fecha. El
  # texto obligatorio lo valida el llamador (servicio/controlador), que es quien
  # responde 422; aqui solo se persiste de forma uniforme.
  def anexar_observacion_cierre!(texto, usuario)
    update!(observacion_cierre: texto,
            observacion_cierre_at: Time.current,
            observacion_cierre_por: usuario)
  end

  # El enganche del reloj (PLZ-01 calcula, aqui solo se guarda la apertura).
  # Recibe los parametros ya resueltos, igual que el propio PresupuestoGarantia.
  # Un proceso con plazo null (reparacion en fabrica) usa el saldo: el tope
  # del presupuesto lo aplica PLZ-01 con el clamp.
  def presupuesto(parametros:, calendario: Helic3::CalendarioHabil.new)
    Helic3::PresupuestoGarantia.new(
      fecha_inicio: abierta_at,
      plazo_etapa_vigente: proceso_visible&.plazo_dias_habiles || parametros.total_dias,
      parametros: parametros,
      calendario: calendario,
      hoy: fecha_corte_reloj
    )
  end

  private

  # El reloj del presupuesto se detiene cuando la garantia se cierra: a partir de
  # cerrada_at ya no consume mas dias. Mientras siga abierta corre hasta hoy. La
  # fecha de cierre se lee en la zona de Colombia, igual que CalendarioHabil.hoy,
  # para no desfasar el dia por la hora UTC guardada.
  def fecha_corte_reloj
    return Helic3::CalendarioHabil.hoy unless cerrada_at

    cerrada_at.in_time_zone(Helic3::CalendarioHabil::ZONA).to_date
  end

  def items_pendientes
    items.reject(&:resuelto?)
  end

  def sellar_apertura_y_presupuesto
    self.abierta_at ||= Time.current
    self.presupuesto_dias_habiles ||= Helic3::Catalogo::Parametro
                                      .find_by(account_id: account_id, clave: 'plazo_total_garantia')
                                      &.valor_entero
  end

  def prefijo_radicado
    Helic3::Catalogo::Parametro.find_by(account_id: account_id, clave: PARAM_PREFIJO)&.valor
  end

  # display_id lo asigna el trigger (secuencia por cuenta, mismo patron del
  # expediente); se relee despues de crear
  def load_attributes_created_by_db_triggers
    self[:display_id] = self.class.find(id)[:display_id]
  end

  def validate_ticket_belongs_to_account
    return if ticket.nil? || ticket.account_id == account_id

    errors.add(:ticket, 'must belong to the same account')
  end

  trigger.before(:insert).for_each(:row) do
    <<~SQL.squish
      EXECUTE format('CREATE SEQUENCE IF NOT EXISTS helic3_garantia_dpid_seq_%s START WITH %s',
                     NEW.account_id,
                     COALESCE((SELECT valor::integer FROM helic3_catalogo_parametros
                               WHERE account_id = NEW.account_id
                                 AND clave = 'radicado_garantia_inicio'), 1));
      NEW.display_id := nextval('helic3_garantia_dpid_seq_' || NEW.account_id);
    SQL
  end
end
