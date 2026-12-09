# frozen_string_literal: true

# BAN-05: los filtros de la Bandeja de PQR, en un solo lugar. El PqrController los
# aplica a la tabla, a las métricas y a Exportar (aplicar_filtros), así que los tres
# cuentan lo mismo; BAN-07 los reutiliza para contar cada opción con todos los
# demás filtros activos (excepto:).
#
# Reglas:
# - Varios parámetros se combinan con Y; varios valores de un mismo parámetro
#   (canal[]=whatsapp&canal[]=manual), con O.
# - Un valor fuera de la lista, un id mal escrito o una fecha inválida se ignora.
#   Ningún parámetro se interpola en SQL.
# - Todo se resuelve con where o subconsultas por id sobre la propia cuenta: ningún
#   JOIN que infle los conteos de las métricas (el buscador q es la excepción
#   heredada: su LEFT JOIN es 1 a 1).
class Helic3::Bandeja::Filtros
  ZONA = Helic3::CalendarioHabil::ZONA

  # Columnas directas del expediente que reciben ids de catálogo (uno o varios).
  COLUMNAS_DE_CATALOGO = %i[categoria_id tipo_id etapa_id motivo_pqr_id].freeze

  ESTADOS_GARANTIA = %w[en_proceso finalizada sin_garantia con_garantia].freeze
  CREADO_POR = %w[agente asesor migrado].freeze
  AMPAROS = { 'dentro' => :dentro, 'fuera' => :fuera, 'sin_fecha' => :sin_fecha_compra }.freeze
  SIN_ASIGNAR = 'sin_asignar'

  # Canal de la conversación de origen por el tipo de su inbox. manual = sin
  # conversación (PQR manual o presencial). Pendiente validarlo con los inboxes
  # reales de producción cuando la línea de WhatsApp quede conectada a Helic3.
  CANALES = {
    'whatsapp' => %w[Channel::Whatsapp],
    'instagram' => %w[Channel::Instagram],
    'messenger' => %w[Channel::FacebookPage]
  }.freeze
  CANAL_MANUAL = 'manual'

  # Cada filtro, por la clave con la que BAN-07 lo excluye al contar sus opciones.
  FILTROS = %i[
    categoria_id tipo_id etapa_id motivo_pqr_id detalle_tipificado_id assignee_id mine q sin_responder
    vencidas plazo vence garantia_estado garantia_proceso_id radicada ciudad centro_operacion canal creado_por
    origen factura producto compra amparo
  ].freeze

  def initialize(account:, user:, params:)
    @account = account
    @user = user
    @params = params
    @parametros = Helic3::Bandeja::Parametros.new(params)
  end

  # Los mismos filtros con un parámetro reemplazado (BAN-07: cuántos casos habría
  # eligiendo esa opción, con todo lo demás igual).
  def con(clave, valor)
    self.class.new(account: @account, user: @user, params: @params.merge(clave => valor))
  end

  def aplicar(scope, excepto: nil)
    (FILTROS - Array(excepto)).reduce(scope) { |acc, filtro| send(:"filtrar_#{filtro}", acc) }
  end

  private

  # --- relaciones limpias de la cuenta para las subconsultas ------------------

  def tickets
    Helic3::Ticket.where(account_id: @account.id)
  end

  def datos
    Helic3::TicketDato.where(account_id: @account.id)
  end

  def por_datos(scope, condicion)
    scope.where(id: condicion.select(:ticket_id))
  end

  # Varias condiciones (relaciones de tickets) unidas con O, como subconsulta.
  def alguna_de(scope, condiciones)
    return scope if condiciones.empty?

    scope.where(id: condiciones.reduce(:or).select(:id))
  end

  # --- caso ------------------------------------------------------------------

  COLUMNAS_DE_CATALOGO.each do |columna|
    define_method(:"filtrar_#{columna}") do |scope|
      lista = @parametros.ids(columna)
      lista.empty? ? scope : scope.where(columna => lista)
    end
  end

  def filtrar_detalle_tipificado_id(scope)
    lista = @parametros.ids(:detalle_tipificado_id)
    lista.empty? ? scope : por_datos(scope, datos.where(detalle_tipificado_id: lista))
  end

  # q busca por nombre del cliente (ficha o contacto), titulo, numero de radicado
  # (el display_id) y por la cedula o el numero de factura de la ficha. Nombres y
  # titulo sin distinguir tildes (BAN-12); cedula, factura y radicado tal cual.
  # references(:contacts) para que el LEFT JOIN conviva con el includes de la tabla.
  def filtrar_q(scope)
    termino = @parametros.texto(:q)
    return scope if termino.nil?

    patron = contiene(termino)
    nombre = contiene(Helic3::Bandeja::Texto.sin_tildes(termino))
    en_ficha = datos.where("cedula ILIKE :q OR factura_numero ILIKE :q OR #{Helic3::Bandeja::Texto.sql_sin_tildes('cliente_nombre')} LIKE :n",
                           q: patron, n: nombre).select(:ticket_id)
    scope.left_joins(conversation: :contact)
         .references(:contacts)
         .where("#{Helic3::Bandeja::Texto.sql_sin_tildes('contacts.name')} LIKE :n OR " \
                "#{Helic3::Bandeja::Texto.sql_sin_tildes('helic3_tickets.title')} LIKE :n OR " \
                "CAST(helic3_tickets.display_id AS TEXT) ILIKE :q OR helic3_tickets.id IN (#{en_ficha.to_sql})",
                q: patron, n: nombre)
  end

  # --- personas --------------------------------------------------------------

  def filtrar_assignee_id(scope)
    lista = @parametros.ids(:assignee_id)
    lista << nil if @parametros.valores(:assignee_id).include?(SIN_ASIGNAR)
    lista.empty? ? scope : scope.where(assignee_id: lista)
  end

  def filtrar_mine(scope)
    @parametros.verdadero?(:mine) ? scope.where(assignee_id: @user.id) : scope
  end

  # --- plazo -----------------------------------------------------------------

  # Tab "Sin responder" (VIS-02): sin sello de respuesta.
  def filtrar_sin_responder(scope)
    @parametros.verdadero?(:sin_responder) ? scope.where(respondida_at: nil) : scope
  end

  # Alias de plazo=vencida que usa la Bandeja del agente (BAN-02).
  def filtrar_vencidas(scope)
    @parametros.verdadero?(:vencidas) ? alguna_de(scope, [plazo.expedientes('vencida')]) : scope
  end

  def filtrar_plazo(scope)
    alguna_de(scope, @parametros.valores(:plazo).filter_map { |estado| plazo.expedientes(estado) })
  end

  def plazo
    @plazo ||= Helic3::Bandeja::Plazo.new(@account)
  end

  # Fecha de radicación y «Vence entre» (la fecha límite de respuesta, respondida
  # o no): <filtro>_desde y <filtro>_hasta.
  { radicada: :radicada_at, vence: :plazo_respuesta_vence_at }.each do |filtro, columna|
    define_method(:"filtrar_#{filtro}") do |scope|
      rango_en_zona(scope, columna, @parametros.fecha(:"#{filtro}_desde"), @parametros.fecha(:"#{filtro}_hasta"))
    end
  end

  # Ambos extremos incluidos, por días de America/Bogota. Un rango al revés se lee
  # al derecho (BAN-12).
  def rango_en_zona(scope, columna, desde, hasta)
    desde, hasta = al_derecho(desde, hasta)
    scope = scope.where(columna => desde.in_time_zone(ZONA)..) if desde
    scope = scope.where(columna => ...(hasta + 1).in_time_zone(ZONA)) if hasta
    scope
  end

  # --- garantía ----------------------------------------------------------------

  # BAN-03: estado de la garantía, independiente de la etapa de la PQR. Sale de
  # cerrada_at, como en el expediente y en Indicadores. con_garantia (BAN-05):
  # cualquiera, en proceso o finalizada. sin_garantia: ticket_id es NOT NULL, así
  # que el NOT IN no tropieza con nulos.
  def filtrar_garantia_estado(scope)
    estado = @parametros.uno_de(:garantia_estado, ESTADOS_GARANTIA).first
    return scope if estado.nil?

    garantias = Helic3::Garantia.where(account_id: @account.id)
    return scope.where.not(id: garantias.select(:ticket_id)) if estado == 'sin_garantia'

    garantias = garantias.where(cerrada_at: nil) if estado == 'en_proceso'
    garantias = garantias.where.not(cerrada_at: nil) if estado == 'finalizada'
    scope.where(id: garantias.select(:ticket_id))
  end

  # BAN-03: el proceso que muestra la columna (proceso_actual, en SQL).
  def filtrar_garantia_proceso_id(scope)
    proceso = @parametros.ids(:garantia_proceso_id).first
    return scope if proceso.nil?

    garantias = Helic3::Garantia.where(account_id: @account.id)
                                .where("#{Helic3::Garantia.sql_proceso_actual} = ?", proceso.to_i)
    scope.where(id: garantias.select(:ticket_id))
  end

  # Mismo cálculo que el aviso del expediente (GAR-09).
  def filtrar_amparo(scope)
    estados = @parametros.uno_de(:amparo, AMPAROS.keys).map { |clave| AMPAROS[clave] }
    alguna_de(scope, estados.map { |estado| Helic3::VigenciaGarantia.expedientes(@account, estado) })
  end

  # --- ubicación y compra ----------------------------------------------------

  # Texto libre de la ficha: exacto, sin tildes, mayúsculas ni espacios de más (BAN-12).
  { ciudad: :ciudad, centro_operacion: :centro_operacion_nombre }.each do |clave, columna|
    define_method(:"filtrar_#{clave}") do |scope|
      lista = @parametros.valores(clave).map { |valor| Helic3::Bandeja::Texto.sin_tildes(valor.squish) }
      return scope if lista.empty?

      por_datos(scope, datos.where("#{Helic3::Bandeja::Texto.ficha_normalizada(columna)} IN (?)", lista))
    end
  end

  def filtrar_factura(scope)
    termino = @parametros.texto(:factura)
    termino ? por_datos(scope, datos.where('factura_numero ILIKE ?', contiene(termino))) : scope
  end

  # El producto suelto o cualquiera de los productos de la factura (jsonb).
  def filtrar_producto(scope)
    termino = @parametros.texto(:producto)
    return scope if termino.nil?

    por_datos(scope, datos.where(
                       'producto_nombre ILIKE :t OR EXISTS (SELECT 1 FROM jsonb_array_elements(productos) h3_p ' \
                       "WHERE h3_p->>'nombre' ILIKE :t)", t: contiene(termino)
                     ))
  end

  def filtrar_compra(scope)
    desde, hasta = al_derecho(@parametros.fecha(:compra_desde), @parametros.fecha(:compra_hasta))
    return scope unless desde || hasta

    compra = datos
    compra = compra.where(factura_fecha: desde..) if desde
    compra = compra.where(factura_fecha: ..hasta) if hasta
    por_datos(scope, compra)
  end

  # BAN-12: Desde posterior a Hasta se intercambian, como lo muestra la etiqueta.
  def al_derecho(desde, hasta)
    desde && hasta && desde > hasta ? [hasta, desde] : [desde, hasta]
  end

  def contiene(termino)
    "%#{ActiveRecord::Base.sanitize_sql_like(termino)}%"
  end

  # --- origen ----------------------------------------------------------------

  def filtrar_canal(scope)
    alguna_de(scope, @parametros.uno_de(:canal, CANALES.keys + [CANAL_MANUAL]).map { |canal| condicion_de_canal(canal) })
  end

  def condicion_de_canal(canal)
    return tickets.where(conversation_id: nil) if canal == CANAL_MANUAL

    conversaciones = Conversation.joins(:inbox)
                                 .where(account_id: @account.id, inboxes: { channel_type: CANALES.fetch(canal) })
    tickets.where(conversation_id: conversaciones.select(:id))
  end

  # pqrs_metadata: origen (agente/humano) lo fija Radicar; migrado, la migración
  # del CRM anterior. Asesor = ni el agente ni migrado.
  def filtrar_creado_por(scope)
    alguna_de(scope, @parametros.uno_de(:creado_por, CREADO_POR).map { |origen| condicion_de_creado_por(origen) })
  end

  def condicion_de_creado_por(origen)
    case origen
    when 'agente' then tickets.origen_agente
    when 'migrado' then tickets.where("helic3_tickets.pqrs_metadata->>'migrado' = 'true'")
    when 'asesor'
      tickets.where("COALESCE(helic3_tickets.pqrs_metadata->>'origen', '') <> 'agente' AND " \
                    "COALESCE(helic3_tickets.pqrs_metadata->>'migrado', '') <> 'true'")
    end
  end

  # Alias de creado_por=agente que usa la Bandeja del agente (BAN-02).
  def filtrar_origen(scope)
    @parametros.valores(:origen).include?('agente') ? scope.origen_agente : scope
  end
end
