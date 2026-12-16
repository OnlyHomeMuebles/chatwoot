# IND-28: pestaña Devoluciones del Dash CX, sobre el Excel de devoluciones de
# dinero (helic3_devoluciones_dinero, IND-27). Los expedientes de devolución
# del CRM (Helic3::Indicadores::Devoluciones) dejan de alimentarla (D5).
#
# - Un solo año a la vez (el de la carga). Filtros: mes de devolución, mes de
#   facturación, tienda y motivo.
# - La facturación sale de las facturas cargadas (helic3_facturas_venta), por
#   mes y tienda: la del mes de la fila en "por mes" y la del año (o del mes
#   filtrado) en "por tienda". La tienda de la devolución y el centro de
#   operación de la factura se comparan sin tildes ni mayúsculas.
# - "Sin tienda" y "Sin motivo" sí se muestran (el Dash CX los omite), para que
#   los totales cuadren.
class Helic3::Indicadores::DevolucionesDinero
  def self.call(account:, filtros: {})
    new(account: account, filtros: filtros).call
  end

  def initialize(account:, filtros: {})
    @account = account
    @filtros = filtros
  end

  def call
    {
      anios_disponibles: anios_disponibles, opciones: opciones, kpis: kpis, mensual: mensual, por_tienda: por_tienda,
      por_motivo: por_motivo, motivo_por_trimestre: motivo_por_trimestre, motivo_por_mes: motivo_por_mes
    }
  end

  private

  attr_reader :account, :filtros

  def anio
    Integer(filtros[:anio], exception: false) || Helic3::Indicadores::Garantias.anio_actual
  end

  def anios_disponibles
    (Helic3::DevolucionDinero.where(account: account).distinct.pluck(:anio) | [Helic3::Indicadores::Garantias.anio_actual])
      .sort.reverse
  end

  # Como el Dash CX, los selectores de tienda y motivo solo traen los valores
  # que tienen devoluciones en el año.
  def opciones
    del_anio = Helic3::DevolucionDinero.where(account: account, anio: anio)
    { tiendas: del_anio.where.not(tienda: nil).distinct.order(:tienda).pluck(:tienda),
      motivos: del_anio.where.not(motivo: nil).distinct.order(:motivo).pluck(:motivo) }
  end

  def kpis
    cantidad = registros.size
    valor_total = suma(registros)
    {
      devoluciones: cantidad, valor_total: valor_total.to_f, promedio: cantidad.zero? ? 0.0 : (valor_total / cantidad).round(2).to_f,
      tiendas_afectadas: registros.filter_map { |r| r[:tienda] }.uniq.size
    }
  end

  # Devoluciones por mes: Mes, Devoluciones, Valor facturación, Valor devuelto,
  # % Dev./Fact., Promedio.
  def mensual
    registros.group_by { |r| r[:mes_devolucion] }.sort.map do |mes, filas|
      devuelto = suma(filas)
      facturado = facturacion(meses: [mes])
      { periodo: periodo(mes), cantidad: filas.size, valor_facturacion: facturado.to_f,
        valor_devuelto: devuelto.to_f, pct_dev_fact: porcentaje(devuelto, facturado),
        promedio: (devuelto / filas.size).round(2).to_f }
    end
  end

  # Por tienda: Tienda, Devoluciones, Valor facturación, Valor devuelto,
  # % Dev./Fact., % Part. Dev.; de mayor a menor valor devuelto.
  def por_tienda
    total = suma(registros)
    meses = filtro_mes(:mes_devolucion) && [filtro_mes(:mes_devolucion)]
    filas = registros.group_by { |r| r[:tienda] }.map { |tienda, del_grupo| fila_tienda(tienda, del_grupo, total, meses) }
    filas.sort_by { |fila| -fila[:valor_devuelto] }
  end

  # "Sin tienda" no tiene facturación con qué compararse.
  def fila_tienda(tienda, filas, total, meses)
    devuelto = suma(filas)
    facturado = tienda && facturacion(meses: meses, tienda: tienda)
    { etiqueta: tienda, valor: tienda, cantidad: filas.size, valor_facturacion: facturado&.to_f, valor_devuelto: devuelto.to_f,
      pct_dev_fact: facturado && porcentaje(devuelto, facturado), pct_participacion: porcentaje(devuelto, total) }
  end

  # Resumen por motivo: Motivo, Cantidad, Valor total, % del total (del valor).
  def por_motivo
    total = suma(registros)
    filas = registros.group_by { |r| r[:motivo] }.map do |motivo, del_grupo|
      { etiqueta: motivo, valor: motivo, cantidad: del_grupo.size, valor_total: suma(del_grupo).to_f,
        pct_total: porcentaje(suma(del_grupo), total) }
    end
    filas.sort_by { |fila| -fila[:valor_total] }
  end

  # Misma forma que la matriz de Garantías (IND-25): {motivo, t1..t4, total}.
  def motivo_por_trimestre
    filas = registros.group_by { |r| r[:motivo] }.map do |motivo, del_grupo|
      conteo = del_grupo.map { |r| ((r[:mes_devolucion] - 1) / 3) + 1 }.tally
      { motivo: motivo, **(1..4).to_h { |trimestre| [:"t#{trimestre}", conteo.fetch(trimestre, 0)] }, total: del_grupo.size }
    end
    filas.sort_by { |fila| -fila[:total] }
  end

  def motivo_por_mes
    filas = registros.group_by { |r| [r[:motivo], r[:mes_devolucion]] }.map do |(motivo, mes), del_grupo|
      { motivo: motivo, periodo: periodo(mes), cantidad: del_grupo.size }
    end
    filas.sort_by { |fila| fila[:periodo] }
  end

  # Pocas filas (un Excel por año): se traen una vez y se agrupan en Ruby.
  def registros
    @registros ||= devoluciones_filtradas.pluck(:valor, :mes_devolucion, :tienda, :motivo).map do |valor, mes, tienda, motivo|
      { valor: valor, mes_devolucion: mes, tienda: tienda, motivo: motivo }
    end
  end

  def devoluciones_filtradas
    scope = Helic3::DevolucionDinero.where(account: account, anio: anio)
    scope = scope.where(mes_devolucion: filtro_mes(:mes_devolucion)) if filtro_mes(:mes_devolucion)
    scope = scope.where(mes_facturacion: filtro_mes(:mes_facturacion)) if filtro_mes(:mes_facturacion)
    scope = scope.where(tienda: filtros[:tienda]) if filtros[:tienda].present?
    scope = scope.where(motivo: filtros[:motivo]) if filtros[:motivo].present?
    scope
  end

  def filtro_mes(clave)
    mes = Integer(filtros[clave], exception: false)
    mes if mes&.between?(1, 12)
  end

  # Subtotal facturado en el año, en los meses dados (todos si nil) y de la
  # tienda dada (o la del filtro; todas si no hay).
  def facturacion(meses: nil, tienda: filtros[:tienda].presence)
    clave = tienda && clave_de(tienda)
    facturas_por_tienda_y_mes.sum do |(centro, mes), subtotal|
      (meses.nil? || meses.include?(mes)) && (clave.nil? || clave_de(centro) == clave) ? subtotal : 0
    end
  end

  def facturas_por_tienda_y_mes
    @facturas_por_tienda_y_mes ||= Helic3::FacturaVenta.where(account: account, fecha: Date.new(anio).all_year)
                                                       .group(:centro_operacion, Arel.sql('EXTRACT(month FROM fecha)::int'))
                                                       .sum(:valor_subtotal)
  end

  def clave_de(nombre)
    Helic3::Indicadores::CentrosGarantias.clave_de(nombre)
  end

  def suma(filas)
    filas.sum { |r| r[:valor] }
  end

  def periodo(mes)
    format('%<anio>d-%<mes>02d', anio: anio, mes: mes)
  end

  def porcentaje(parte, total)
    return nil if total.to_d.zero?

    ((parte.to_d / total.to_d) * 100).round(2).to_f
  end
end
