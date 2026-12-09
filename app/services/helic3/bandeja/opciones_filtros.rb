# frozen_string_literal: true

# BAN-07: opciones de cada filtro de la Bandeja de PQR y cuántos casos tiene cada
# una. El conteo de un filtro se hace con todos los demás filtros activos menos él
# mismo, para que elegir una ciudad no deje las otras en cero. La regla de cada
# filtro es la de Helic3::Bandeja::Filtros: aquí solo se cuenta.
#
# Forma: { total:, <parametro>: [{ value:, label:, count: }] }, con la clave igual
# al nombre del parámetro del endpoint. Las listas fijas (plazo, canal, creado_por,
# amparo, garantia_estado) no traen label: sus textos viven en el i18n del frontend.
class Helic3::Bandeja::OpcionesFiltros
  CATALOGOS = {
    categoria_id: Helic3::Catalogo::Categoria,
    tipo_id: Helic3::Catalogo::Tipo,
    etapa_id: Helic3::Catalogo::EtapaPqr,
    motivo_pqr_id: Helic3::Catalogo::MotivoPqr
  }.freeze

  LISTAS_FIJAS = {
    garantia_estado: Helic3::Bandeja::Filtros::ESTADOS_GARANTIA,
    canal: Helic3::Bandeja::Filtros::CANALES.keys + [Helic3::Bandeja::Filtros::CANAL_MANUAL],
    creado_por: Helic3::Bandeja::Filtros::CREADO_POR,
    amparo: Helic3::Bandeja::Filtros::AMPAROS.keys
  }.freeze

  def initialize(account:, user:, params:)
    @account = account
    @filtros = Helic3::Bandeja::Filtros.new(account: account, user: user, params: params)
  end

  def call
    opciones = CATALOGOS.to_h { |clave, modelo| [clave, catalogo(clave, modelo)] }
    opciones.merge!(LISTAS_FIJAS.to_h { |clave, valores| [clave, lista_fija(clave, valores)] })
    opciones.merge(
      total: @filtros.aplicar(tickets).count,
      detalle_tipificado_id: detalles,
      assignee_id: responsables,
      garantia_proceso_id: procesos_garantia,
      plazo: lista_fija(:plazo, Helic3::Bandeja::Plazo::ESTADOS.select { |estado| plazo.disponible?(estado) }),
      ciudad: texto_libre(:ciudad, :ciudad),
      centro_operacion: texto_libre(:centro_operacion, :centro_operacion_nombre)
    )
  end

  private

  def tickets
    Helic3::Ticket.where(account_id: @account.id)
  end

  def sin(clave)
    @filtros.aplicar(tickets, excepto: clave)
  end

  def opcion(value, label, conteos)
    { value: value, label: label, count: conteos.fetch(value, 0) }
  end

  # Registros activos del catálogo más los inactivos que todavía tienen casos en
  # la cuenta (BAN-12): desactivar un valor en Parámetros lo quita al radicar, no
  # del filtro. En uso se mide sin filtros, para que las opciones no aparezcan y
  # desaparezcan al filtrar. Orden: posición del catálogo.
  def catalogo(clave, modelo)
    conteos = sin(clave).group(clave).count
    en_uso = tickets.where.not(clave => nil).select(clave)
    visibles(modelo, en_uso).map { |registro| opcion(registro.id, registro.nombre, conteos) }
  end

  def detalles
    conteos = fichas_de(sin(:detalle_tipificado_id)).group(:detalle_tipificado_id).count
    en_uso = Helic3::TicketDato.where(account_id: @account.id).where.not(detalle_tipificado_id: nil)
                               .select(:detalle_tipificado_id)
    visibles(Helic3::Catalogo::DetalleTipificado, en_uso).map { |detalle| opcion(detalle.id, detalle.nombre, conteos) }
  end

  def procesos_garantia
    garantias = Helic3::Garantia.where(account_id: @account.id, ticket_id: sin(:garantia_proceso_id).select(:id))
    conteos = garantias.group(Arel.sql(Helic3::Garantia.sql_proceso_actual)).count
    en_uso = Helic3::Garantia.where(account_id: @account.id).select(Arel.sql(Helic3::Garantia.sql_proceso_actual))
    visibles(Helic3::Catalogo::ProcesoGarantia, en_uso).map { |proceso| opcion(proceso.id, proceso.nombre, conteos) }
  end

  def visibles(modelo, en_uso)
    base = modelo.where(account_id: @account.id)
    base.where(activo: true).or(base.where(id: en_uso)).order(:posicion)
  end

  # Sin asignar primero y luego los agentes de la cuenta por nombre.
  def responsables
    conteos = sin(:assignee_id).group(:assignee_id).count
    agentes = @account.users.order(:name).map { |usuario| opcion(usuario.id, usuario.name, conteos) }
    [{ value: Helic3::Bandeja::Filtros::SIN_ASIGNAR, label: nil, count: conteos.fetch(nil, 0) }] + agentes
  end

  # Cada valor se cuenta con el mismo filtro que lo aplica, con ese valor elegido.
  def lista_fija(clave, valores)
    valores.map { |valor| { value: valor, label: nil, count: @filtros.con(clave, valor).aplicar(tickets).count } }
  end

  # Texto libre de la ficha: las opciones son los valores distintos de la cuenta,
  # agrupados sin distinguir tildes, mayúsculas ni espacios de más (como los
  # compara el filtro). Se muestra la forma más usada; en empate, la primera alfabética.
  def texto_libre(clave, columna)
    normalizado = Helic3::Bandeja::Texto.ficha_normalizada(columna)
    escrito = "BTRIM(REGEXP_REPLACE(#{columna}, '\\s+', ' ', 'g'))"
    conteos = fichas_de(sin(clave)).group(Arel.sql(normalizado)).count
    fichas_de(tickets).where("#{normalizado} <> ''")
                      .group(Arel.sql(normalizado))
                      .order(Arel.sql('2'))
                      .pluck(Arel.sql(normalizado), Arel.sql("MODE() WITHIN GROUP (ORDER BY #{escrito})"))
                      .map { |clave_normal, label| { value: label, label: label, count: conteos.fetch(clave_normal, 0) } }
  end

  def fichas_de(expedientes)
    Helic3::TicketDato.where(account_id: @account.id, ticket_id: expedientes.select(:id))
  end

  def plazo
    @plazo ||= Helic3::Bandeja::Plazo.new(@account)
  end
end
