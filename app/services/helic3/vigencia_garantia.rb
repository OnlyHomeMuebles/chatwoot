# frozen_string_literal: true

# GAR-09: estado de vigencia de la garantía de un expediente. Se calcula contra la
# fecha de RADICACIÓN (no la de hoy): un caso que entró dentro del amparo no cambia
# de estado mientras se atiende. Informa, no bloquea; la excepción de la madera va
# solo en el texto del aviso (el cálculo no mira el detalle tipificado).
#
# El plazo sale del parámetro amparo_garantia (el mismo que lee pqrs_agent): ningún
# número de negocio vive aquí. Devuelve datos crudos (símbolos, fechas, enteros); el
# frontend arma los textos con i18n.
class Helic3::VigenciaGarantia
  ZONA = Helic3::CalendarioHabil::ZONA
  CLAVE_AMPARO = 'amparo_garantia'

  ESTADOS = %i[dentro fuera sin_fecha_compra].freeze

  # Fecha de radicación en SQL: la misma de #fecha_radicacion (radicada_at, o
  # created_at si viniera nula, como fecha en America/Bogota). Las columnas se
  # guardan en UTC sin zona.
  SQL_FECHA_RADICACION = "((COALESCE(helic3_tickets.radicada_at, helic3_tickets.created_at) AT TIME ZONE 'UTC') " \
                         "AT TIME ZONE '#{ZONA}')::date".freeze

  def self.para(ticket)
    new(ticket).calcular
  end

  # El plazo del amparo en meses, o nil (con log) si la cuenta no lo tiene.
  def self.amparo_meses(account)
    valor = Helic3::Catalogo::Parametro.find_by(account: account, clave: CLAVE_AMPARO)&.valor_entero
    Rails.logger.error("[VigenciaGarantia] falta el parámetro #{CLAVE_AMPARO} (cuenta #{account.id})") if valor.nil?
    valor
  end

  # BAN-05: la misma regla de #calcular en SQL, para filtrar la bandeja. Devuelve
  # los expedientes de garantía de la cuenta en el estado pedido. Sin el parámetro
  # el aviso no se pinta en ningún expediente, así que no devuelve ninguno.
  # Postgres suma meses como Date#advance: el 31 de enero + 1 mes es el 28 de febrero.
  def self.expedientes(account, estado)
    amparo = amparo_meses(account)
    return Helic3::Ticket.none if amparo.nil?

    de_garantia = expedientes_de_garantia(account).left_joins(:datos)
    return de_garantia.where(helic3_ticket_datos: { factura_fecha: nil }) if estado == :sin_fecha_compra

    comparacion = estado == :dentro ? '<=' : '>'
    de_garantia.where.not(helic3_ticket_datos: { factura_fecha: nil })
               .where("#{SQL_FECHA_RADICACION} #{comparacion} " \
                      '(helic3_ticket_datos.factura_fecha + make_interval(months => ?))::date', amparo)
  end

  # Mismo criterio que #expediente_de_garantia?: categoría Garantía o con garantía abierta.
  def self.expedientes_de_garantia(account)
    tickets = Helic3::Ticket.where(account_id: account.id)
    categoria = Helic3::Catalogo::Categoria.where(account_id: account.id, codigo: 'garantia').select(:id)
    tickets.where(categoria_id: categoria)
           .or(tickets.where(id: Helic3::Garantia.where(account_id: account.id).select(:ticket_id)))
  end
  private_class_method :expedientes_de_garantia

  def initialize(ticket)
    @ticket = ticket
  end

  # nil cuando el expediente no es de garantía (no se pinta aviso) o cuando falta el
  # parámetro en la cuenta (no rompe el expediente, solo no avisa + log del error).
  def calcular
    return nil unless expediente_de_garantia?

    amparo = amparo_meses
    return nil if amparo.nil?

    {
      estado: estado(amparo),
      fecha_radicacion: fecha_radicacion,
      factura_fecha: factura_fecha,
      amparo_meses: amparo,
      amparo_hasta: amparo_hasta(amparo),
      antiguedad_meses: antiguedad_meses
    }
  end

  private

  # Solo en expedientes de categoría Garantía o que ya tengan una garantía abierta.
  def expediente_de_garantia?
    @ticket.categoria&.codigo == 'garantia' || @ticket.garantia.present?
  end

  def amparo_meses
    self.class.amparo_meses(@ticket.account)
  end

  def factura_fecha
    return @factura_fecha if defined?(@factura_fecha)

    @factura_fecha = @ticket.datos&.factura_fecha
  end

  # radicada_at como fecha (sin hora) en America/Bogota; created_at si viniera nula.
  def fecha_radicacion
    @fecha_radicacion ||= (@ticket.radicada_at || @ticket.created_at).in_time_zone(ZONA).to_date
  end

  def amparo_hasta(amparo)
    return nil unless factura_fecha

    factura_fecha.advance(months: amparo)
  end

  # Comparación inclusiva: el día del vencimiento todavía está dentro.
  def estado(amparo)
    return :sin_fecha_compra unless factura_fecha

    fecha_radicacion <= amparo_hasta(amparo) ? :dentro : :fuera
  end

  # Meses completos entre la compra y la radicación (p. ej. 26 = 2 años y 2 meses).
  def antiguedad_meses
    return nil unless factura_fecha

    meses = ((fecha_radicacion.year - factura_fecha.year) * 12) +
            (fecha_radicacion.month - factura_fecha.month)
    meses -= 1 if fecha_radicacion.day < factura_fecha.day
    [meses, 0].max
  end
end
