# IND-22: detalle mensual y trimestral de Garantias como el Dash CX -- por
# periodo, garantias, facturas, ratio, solucionadas, en gestion y subtotal.
# Vive aparte de Helic3::Indicadores::Garantias (mismo criterio que
# DesgloseTrimestral): es la unica seccion que cruza las dos tablas.
#
# Aparece todo periodo con garantias O con facturas: un mes con ventas y sin
# garantias sale con 0 y ratio 0%. Una consulta agrupada por tabla y metrica,
# nunca una por fila. Las facturas llegan ya filtradas solo por año, mes y
# centro de operacion: son el denominador.
class Helic3::Indicadores::PeriodosGarantias
  def self.ratio_de(garantias, facturas)
    return 0.0 if facturas.zero?

    (garantias.to_f / facturas * 100).round(2)
  end

  # El selector de Año solo ofrece años con garantias o facturas, mas el año
  # en curso (el valor por defecto aunque todavia no tenga datos).
  def self.anios_disponibles(account, fecha_garantia_sql)
    anios = Helic3::Garantia.where(account: account).distinct
                            .pluck(Arel.sql("EXTRACT(year FROM #{fecha_garantia_sql})::int"))
    anios |= Helic3::FacturaVenta.where(account: account).distinct.pluck(Arel.sql('EXTRACT(year FROM fecha)::int'))
    (anios | [Helic3::Indicadores::Garantias.anio_actual]).sort.reverse
  end

  def initialize(garantias:, facturas:, fecha_garantia_sql:)
    @garantias = garantias
    @facturas = facturas
    @fecha_garantia_sql = fecha_garantia_sql
  end

  def mensual
    agrupar('month') { |fecha| fecha.strftime('%Y-%m') }
  end

  def trimestral
    agrupar('quarter') { |fecha| "#{fecha.year}-T#{((fecha.month - 1) / 3) + 1}" }
  end

  private

  attr_reader :garantias, :facturas, :fecha_garantia_sql

  # CA: "no aparecen meses posteriores al actual" -- el limite se calcula en
  # hora de Bogota, igual que la fecha agrupada de las garantias.
  def agrupar(unidad, &)
    limite = Time.current.in_time_zone(Helic3::CalendarioHabil::ZONA).to_date.end_of_month
    conteos = conteos_de(unidad)
    fechas = (conteos[:cantidad].keys | conteos[:facturas].keys).reject { |fecha| fecha > limite }
    fechas.sort.map { |fecha| fila(fecha, conteos, &) }
  end

  def conteos_de(unidad)
    por_garantia = Arel.sql("DATE_TRUNC('#{unidad}', #{fecha_garantia_sql})")
    por_factura = Arel.sql("DATE_TRUNC('#{unidad}', fecha::timestamp)")
    {
      cantidad: por_fecha(garantias.group(por_garantia).count),
      solucionadas: por_fecha(garantias.where.not(cerrada_at: nil).group(por_garantia).count),
      facturas: por_fecha(facturas.group(por_factura).count),
      subtotal: por_fecha(facturas.group(por_factura).sum(:valor_subtotal))
    }
  end

  def por_fecha(conteos)
    conteos.transform_keys(&:to_date)
  end

  def fila(fecha, conteos)
    cantidad = conteos[:cantidad][fecha] || 0
    resueltas = conteos[:solucionadas][fecha] || 0
    facturas = conteos[:facturas][fecha] || 0
    { periodo: yield(fecha), cantidad: cantidad, facturas: facturas, ratio: self.class.ratio_de(cantidad, facturas),
      solucionadas: resueltas, en_proceso: cantidad - resueltas, subtotal: (conteos[:subtotal][fecha] || 0).to_f }
  end
end
