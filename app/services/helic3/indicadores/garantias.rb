# IND-01: los indicadores de garantias que hoy se consultan en el Dash CX (Apps
# Script externo), calculados con las tablas propias del modulo. Todo se resuelve
# con GROUP BY y, por cada desglose, una consulta aparte para traducir ids a
# nombres (UNA consulta por tabla, nunca dentro de un bucle) -- el numero de
# consultas no crece con el volumen de garantias.
#
# Unidad de conteo (decision de Karen, confirmada 6-oct): las tarjetas y el
# detalle mensual/trimestral/ciudad cuentan RADICADOS (helic3_garantias, una
# solicitud con varios productos es un solo radicado); los desgloses por
# motivo, detalle y proceso cuentan PRODUCTOS (helic3_garantia_items), porque
# un mismo radicado puede tener un producto resuelto y otro en curso bajo
# motivos distintos.
class Helic3::Indicadores::Garantias
  # abierta_at es un timestamp sin zona en UTC. Agrupar/filtrar directo sobre esa
  # columna corre el riesgo de que una garantia abierta el 31 a las 9pm en Bogota
  # (2am UTC del dia siguiente) caiga en el mes/trimestre equivocado, lo cual
  # tambien podria desalinear estas cifras frente al Dash CX en los cierres de
  # mes. Se convierte explicitamente a la zona del modulo antes de truncar/extraer.
  FECHA_LOCAL = "(abierta_at AT TIME ZONE 'UTC') AT TIME ZONE '#{Helic3::CalendarioHabil::ZONA}'".freeze
  # Calificada con la tabla, para el join del item con la garantia (mismo criterio que
  # Devoluciones): el item no tiene fecha, la hereda del radicado padre.
  FECHA_LOCAL_ITEM = "(helic3_garantias.abierta_at AT TIME ZONE 'UTC') " \
                     "AT TIME ZONE '#{Helic3::CalendarioHabil::ZONA}'".freeze

  # IND-22: Indicadores muestra un solo año a la vez; sin anio en la peticion
  # se usa el año en curso en hora de Bogota (lo aplica el controlador).
  ESTADOS = %w[solucionada en_gestion].freeze

  def self.call(account:, filtros: {})
    new(account: account, filtros: filtros).call
  end

  def self.anio_actual
    Time.current.in_time_zone(Helic3::CalendarioHabil::ZONA).year
  end

  def initialize(account:, filtros: {})
    @account = account
    @filtros = filtros
  end

  def call
    {
      kpis: kpis,
      anios_disponibles: Helic3::Indicadores::PeriodosGarantias.anios_disponibles(account, FECHA_LOCAL),
      mensual: periodos.mensual,
      trimestral: periodos.trimestral,
      **centros_resumen,
      por_motivo: por_motivo,
      por_detalle: por_detalle,
      por_proceso: por_proceso,
      **productos_resumen,
      motivo_por_trimestre: motivo_desglose.por_trimestre,
      motivo_por_mes: motivo_desglose.por_mes,
      detalle_por_trimestre: detalle_desglose.por_trimestre,
      detalle_por_mes: detalle_desglose.por_mes
    }
  end

  # Vive en su propia clase (mismo criterio de DevolucionesCasos, PR #149):
  # es una responsabilidad aparte de los agregados de #call.
  def casos(pagina: 1)
    Helic3::Indicadores::GarantiasCasos
      .new(account: account, garantias_filtradas: garantias_filtradas)
      .listar(pagina: pagina)
  end

  # IND-24: las garantias de un producto, una por una, con los filtros de la pestaña.
  def detalle_producto(nombre)
    productos.detalle(nombre)
  end

  private

  attr_reader :account, :filtros

  def kpis
    base = garantias_filtradas
    garantias = base.count
    facturas = facturas_filtradas.count
    {
      garantias: garantias,
      solucionadas: base.where.not(cerrada_at: nil).count,
      en_proceso: base.where(cerrada_at: nil).count,
      productos: items_filtrados.count,
      facturas: facturas,
      ratio: ratio_de(garantias, facturas),
      subtotal: facturas_filtradas.sum(:valor_subtotal).to_f
    }
  end

  # Detalle mensual y trimestral. IND-22: cada periodo trae ademas facturas,
  # ratio y subtotal (ver PeriodosGarantias).
  def periodos
    @periodos ||= Helic3::Indicadores::PeriodosGarantias.new(
      garantias: garantias_filtradas, facturas: facturas_filtradas, fecha_garantia_sql: FECHA_LOCAL
    )
  end

  # IND-23: centro de operacion por TIENDA, cruzando la ficha de la garantia
  # con el "Desc. C.O." de las facturas (ver CentrosGarantias).
  def centros_resumen
    { por_centro: centros.por_centro, centro_por_mes: centros.por_mes, centros_disponibles: centros_disponibles }
  end

  def centros
    @centros ||= Helic3::Indicadores::CentrosGarantias.new(
      garantias: garantias_filtradas, facturas: facturas_filtradas, fecha_garantia_sql: FECHA_LOCAL_ITEM
    )
  end

  # El filtro ofrece las tiendas con datos en el año elegido, sin importar los
  # demas filtros (si no, al elegir una tienda desaparecerian las otras).
  def centros_disponibles
    facturas = Helic3::FacturaVenta.where(account: account)
    facturas = facturas.where('EXTRACT(year FROM fecha) = ?', filtro_entero(:anio)) if filtro_entero(:anio)
    Helic3::Indicadores::CentrosGarantias.new(garantias: garantias_del_anio, facturas: facturas,
                                              fecha_garantia_sql: FECHA_LOCAL_ITEM).opciones
  end

  def garantias_del_anio
    scope = Helic3::Garantia.where(account: account)
    filtro_entero(:anio) ? scope.where("EXTRACT(year FROM #{FECHA_LOCAL_ITEM}) = ?", filtro_entero(:anio)) : scope
  end

  # IND-24: ranking, "sin producto" y detalle sobre los productos ya filtrados; el
  # selector ofrece los productos del año, sin importar los demas filtros.
  def productos_resumen
    { por_producto: productos.ranking, sin_producto: productos.sin_producto,
      productos_disponibles: productos_del_anio.disponibles }
  end

  def productos
    @productos ||= productos_de(items_filtrados)
  end

  def productos_del_anio
    productos_de(Helic3::GarantiaItem.where(garantia_id: garantias_del_anio.select(:id)))
  end

  def productos_de(items)
    Helic3::Indicadores::ProductosGarantias.new(account: account, items: items, fecha_local_sql: FECHA_LOCAL_ITEM)
  end

  def ratio_de(garantias, facturas)
    Helic3::Indicadores::PeriodosGarantias.ratio_de(garantias, facturas)
  end

  def facturas_filtradas
    scope = Helic3::FacturaVenta.where(account: account)
    anio = filtro_entero(:anio)
    mes = filtro_entero(:mes)
    scope = scope.where('EXTRACT(year FROM fecha) = ?', anio) if anio
    scope = scope.where('EXTRACT(month FROM fecha) = ?', mes) if mes
    Helic3::Indicadores::CentrosGarantias.filtrar_facturas(scope, filtros[:centro_operacion])
  end

  def por_motivo
    conteos = items_filtrados.group(:motivo_garantia_id).count
    nombres = Helic3::Catalogo::MotivoGarantia.where(id: conteos.keys.compact).pluck(:id, :nombre).to_h
    ordenar_por_cantidad(conteos) { |id| nombres[id] }
  end

  def por_detalle
    conteos = items_filtrados.group(:detalle_tipificado_id).count
    nombres = Helic3::Catalogo::DetalleTipificado.where(id: conteos.keys.compact).pluck(:id, :nombre).to_h
    ordenar_por_cantidad(conteos) { |id| nombres[id] }
  end

  def por_proceso
    conteos = items_filtrados.group(:proceso_id).count
    nombres = Helic3::Catalogo::ProcesoGarantia.where(id: conteos.keys.compact).pluck(:id, :nombre).to_h
    ordenar_por_cantidad(conteos) { |id| nombres[id] }
  end

  # Paridad con el Dash CX ("Garantías por motivo"/"Detalle tipificado"): la matriz
  # trimestre + despliegue por mes vive en DesgloseTrimestral, compartida con Devoluciones.
  # Memoizado porque #call pide trimestre y mes del mismo desglose.
  def motivo_desglose
    @motivo_desglose ||= desglose(:motivo_garantia_id, Helic3::Catalogo::MotivoGarantia, :motivo)
  end

  def detalle_desglose
    @detalle_desglose ||= desglose(:detalle_tipificado_id, Helic3::Catalogo::DetalleTipificado, :detalle)
  end

  def desglose(columna, catalogo_clase, campo)
    Helic3::Indicadores::DesgloseTrimestral.new(
      items_con_fecha: items_filtrados.joins(:garantia), fecha_local_sql: FECHA_LOCAL_ITEM,
      columna: columna, catalogo_clase: catalogo_clase, campo: campo
    )
  end

  def ordenar_por_cantidad(conteos)
    conteos.map { |id, cantidad| { etiqueta: yield(id), cantidad: cantidad } }
           .sort_by { |fila| -fila[:cantidad] }
  end

  def garantias_filtradas
    scope = Helic3::Garantia.where(account: account)
    anio = filtro_entero(:anio)
    mes = filtro_entero(:mes)
    scope = scope.where("EXTRACT(year FROM #{FECHA_LOCAL}) = ?", anio) if anio
    scope = scope.where("EXTRACT(month FROM #{FECHA_LOCAL}) = ?", mes) if mes
    scope = Helic3::Indicadores::CentrosGarantias.filtrar_garantias(scope, account, filtros[:centro_operacion])
    filtrar_por_item(filtrar_por_estado(scope))
  end

  # IND-22: "Etapa" del Dash CX -- Solucionada / En gestion. El valor ya llega
  # validado por el controlador (ESTADOS).
  def filtrar_por_estado(scope)
    case filtros[:estado]
    when 'solucionada' then scope.where.not(cerrada_at: nil)
    when 'en_gestion' then scope.where(cerrada_at: nil)
    else scope
    end
  end

  # N1 (revision de Jhan, PR #113): anio/mes no numericos (p. ej. un parametro
  # manipulado) hacian que Postgres comparara numeric con texto y tumbaran la
  # consulta con un 500. Un valor invalido simplemente se ignora, como si no
  # se hubiera filtrado.
  def filtro_entero(clave)
    Integer(filtros[clave])
  rescue ArgumentError, TypeError
    nil
  end

  # columna directa del item -> filtro del mismo nombre (mismo patron de
  # PqrController#aplicar_filtros: reduce en vez de un if por filtro).
  FILTROS_ITEM_DIRECTOS = %i[motivo_garantia_id detalle_tipificado_id proceso_id].freeze

  # Los filtros de producto viven en el ITEM, no en la garantia; dejan pasar el
  # radicado si AL MENOS un item cumple, sin duplicarlo (id IN subquery, no un
  # join que multiplicaria la fila por cada item que haga match).
  def filtrar_por_item(scope)
    return scope unless filtro_de_item?

    items = FILTROS_ITEM_DIRECTOS.reduce(Helic3::GarantiaItem.where(account: account)) do |acc, columna|
      filtros[columna].present? ? acc.where(columna => filtros[columna]) : acc
    end
    # IND-24: el producto se elige de un selector, asi que se compara exacto.
    items = items.where(producto_nombre: filtros[:producto]) if filtros[:producto].present?

    scope.where(id: items.select(:garantia_id))
  end

  def filtro_de_item?
    filtros.values_at(*FILTROS_ITEM_DIRECTOS, :producto).any?(&:present?)
  end

  # Los desgloses por producto/motivo/detalle/proceso cuentan PRODUCTOS de las
  # garantias YA filtradas (incluye todos los items del radicado, no solo el
  # que hizo match con el filtro -- filtrar por motivo "tela motosa" debe seguir
  # mostrando el resto de productos de esa misma garantia en los demas desgloses).
  def items_filtrados
    Helic3::GarantiaItem.where(garantia_id: garantias_filtradas.select(:id))
  end
end
