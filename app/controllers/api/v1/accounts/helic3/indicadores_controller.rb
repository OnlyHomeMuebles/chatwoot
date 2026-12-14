# IND-01: endpoint de solo lectura para la seccion "Indicadores" (garantias y
# PQR por mes, trimestre, motivo, detalle, producto, ciudad y responsable).
# Mismo criterio de autorizacion que PqrController: index? es true para
# cualquier agente de la cuenta, la restriccion de la pestana Carga de Datos
# (solo administradores) llega con IND-03.
class Api::V1::Accounts::Helic3::IndicadoresController < Api::V1::Accounts::BaseController
  before_action :check_authorization

  before_action :validar_estado, only: %i[garantias garantias_casos garantias_csv garantias_producto]

  def garantias
    @indicadores = Helic3::Indicadores::Garantias.call(account: Current.account, filtros: filtros_garantias)
  end

  def pqr
    @indicadores = Helic3::Indicadores::Pqr.call(account: Current.account, filtros: filtros_pqr)
  end

  # Resumen "Todas las PQR" (mockup v12): Garantias + Derechos de Peticion
  # juntos, solo anio/mes como filtro compartido.
  def todas
    @indicadores = Helic3::Indicadores::Todas.call(account: Current.account, filtros: filtros_todas)
  end

  # IND-28: la pestaña Devoluciones del Dash CX, sobre el Excel de devoluciones
  # de dinero (IND-27). Los expedientes de devolución ya no la alimentan (D5);
  # su listado de casos sigue en #devoluciones_casos.
  def devoluciones
    @indicadores = Helic3::Indicadores::DevolucionesDinero.call(account: Current.account, filtros: filtros_devoluciones_dinero)
  end

  # Detalle de clientes y casos (mockup v12): paginado y ordenado por urgencia,
  # con los mismos filtros de #garantias -- se pide aparte porque, a
  # diferencia de los agregados de #garantias, no tiene sentido recalcularlo
  # en cada filtro si lo unico que cambio fue la pagina.
  def garantias_casos
    servicio = Helic3::Indicadores::Garantias.new(account: Current.account, filtros: filtros_garantias)
    @casos = servicio.casos(pagina: params[:pagina])
  end

  # IND-24: modal "Detalle: {producto}" -- cada garantia del producto, con los
  # mismos filtros de la pestaña (el producto es a la vez el filtro y el nombre).
  def garantias_producto
    return render json: { error: 'producto requerido' }, status: :unprocessable_entity if params[:producto].blank?

    servicio = Helic3::Indicadores::Garantias.new(account: Current.account, filtros: filtros_garantias)
    @detalle = servicio.detalle_producto(params[:producto])
  end

  def devoluciones_casos
    servicio = Helic3::Indicadores::Devoluciones.new(account: Current.account, filtros: filtros_devoluciones)
    @casos = servicio.casos(pagina: params[:pagina])
  end

  # IND-05: la misma tabla que se esta viendo en pantalla, con los mismos
  # filtros, descargada en CSV. Nunca se calcula nada que la tabla no muestre
  # ya -- esto solo reempaqueta la respuesta de los servicios existentes.
  SECCIONES_GARANTIAS = %w[mensual trimestral por_centro por_motivo por_detalle por_proceso por_producto
                           motivo_por_trimestre detalle_por_trimestre].freeze

  def garantias_csv
    return render_seccion_invalida unless SECCIONES_GARANTIAS.include?(params[:seccion])

    datos = Helic3::Indicadores::Garantias.call(account: Current.account, filtros: filtros_garantias)
    enviar_csv("indicadores-garantias-#{params[:seccion]}", *filas_garantias(datos, params[:seccion]))
  end

  SECCIONES_PQR = %w[mensual trimestral motivo_por_trimestre por_motivo por_tipo por_categoria por_resultado
                     por_responsable].freeze

  def pqr_csv
    return render_seccion_invalida unless SECCIONES_PQR.include?(params[:seccion])

    datos = Helic3::Indicadores::Pqr.call(account: Current.account, filtros: filtros_pqr)
    enviar_csv("indicadores-pqr-#{params[:seccion]}", *filas_pqr(datos, params[:seccion]))
  end

  SECCIONES_DEVOLUCIONES = %w[mensual por_tienda por_motivo motivo_por_trimestre].freeze

  def devoluciones_csv
    return render_seccion_invalida unless SECCIONES_DEVOLUCIONES.include?(params[:seccion])

    datos = Helic3::Indicadores::DevolucionesDinero.call(account: Current.account, filtros: filtros_devoluciones_dinero)
    enviar_csv("indicadores-devoluciones-#{params[:seccion]}", *filas_devoluciones(datos, params[:seccion]))
  end

  private

  def check_authorization
    authorize(Helic3::Ticket, :index?)
  end

  FILTROS_GARANTIAS = %i[anio mes centro_operacion motivo_garantia_id detalle_tipificado_id proceso_id
                         producto estado].freeze

  # IND-22: un solo año a la vez -- sin anio se ven los datos del año en curso.
  def filtros_garantias
    filtros = params.permit(*FILTROS_GARANTIAS).to_h.symbolize_keys
    filtros[:anio] = Helic3::Indicadores::Garantias.anio_actual if filtros[:anio].blank?
    filtros
  end

  def validar_estado
    return if params[:estado].blank? || Helic3::Indicadores::Garantias::ESTADOS.include?(params[:estado])

    render json: { error: 'estado invalido' }, status: :unprocessable_entity
  end

  FILTROS_PQR = %i[anio mes tipo_id categoria_id motivo_pqr_id assignee_id resultado_id].freeze

  # IND-26: un solo año a la vez, como Garantías.
  def filtros_pqr
    filtros = params.permit(*FILTROS_PQR).to_h.symbolize_keys
    filtros[:anio] = Helic3::Indicadores::Garantias.anio_actual if filtros[:anio].blank?
    filtros
  end

  FILTROS_TODAS = %i[anio mes].freeze

  def filtros_todas
    params.permit(*FILTROS_TODAS).to_h.symbolize_keys
  end

  FILTROS_DEVOLUCIONES = %i[anio mes cobertura_ciudad_id motivo_devolucion_id detalle_tipificado_id proceso_id
                            producto].freeze

  def filtros_devoluciones
    params.permit(*FILTROS_DEVOLUCIONES).to_h.symbolize_keys
  end

  FILTROS_DEVOLUCIONES_DINERO = %i[anio mes_devolucion mes_facturacion tienda motivo].freeze

  # IND-28: un solo año a la vez, como Garantías.
  def filtros_devoluciones_dinero
    filtros = params.permit(*FILTROS_DEVOLUCIONES_DINERO).to_h.symbolize_keys
    filtros[:anio] = Helic3::Indicadores::Garantias.anio_actual if filtros[:anio].blank?
    filtros
  end

  def render_seccion_invalida
    render json: { error: 'seccion invalida o faltante' }, status: :unprocessable_entity
  end

  # "Sin ciudad"/"Sin tipo"/etc. aqui SI van quemados en español (a diferencia
  # del JSON de #garantias/#pqr, que devuelve nil a proposito para que el
  # frontend traduzca): un CSV no tiene capa de i18n, y el texto debe ser
  # identico al que ya ve Karen en la tabla en pantalla.
  FALLBACK_ETIQUETA = {
    'por_tienda' => 'Sin tienda',
    'por_motivo' => 'Sin motivo',
    'por_detalle' => 'Sin detalle',
    'por_proceso' => 'Sin etapa',
    'por_tipo' => 'Sin tipo',
    'por_categoria' => 'Sin categoría',
    'por_resultado' => 'Sin resultado',
    'por_responsable' => 'Sin asignar'
  }.freeze

  # IND-22: mensual y trimestral de Garantias traen las 7 columnas de la tabla
  # en pantalla (como el Dash CX). IND-23: el centro de operacion, las 4 de la
  # tabla de tiendas.
  def filas_garantias(datos, seccion)
    return filas_centro(datos[:por_centro]) if seccion == 'por_centro'
    return filas_matriz(datos, MATRICES_GARANTIAS[seccion], seccion) if MATRICES_GARANTIAS.key?(seccion)
    return filas_etiqueta_cantidad(datos[seccion.to_sym], seccion) unless %w[mensual trimestral].include?(seccion)

    encabezados = [seccion == 'mensual' ? 'Mes' : 'Trimestre', 'Garantías', 'Facturas', 'Ratio', 'Solucionadas',
                   'Gestión', 'Subtotal']
    filas = datos[seccion.to_sym].map do |f|
      [etiqueta_periodo(f[:periodo]), f[:cantidad], f[:facturas], f[:ratio], f[:solucionadas], f[:en_proceso], f[:subtotal]]
    end
    [encabezados, filas]
  end

  # El periodo con el texto de la tabla en pantalla ("Enero", "T1 (Ene–Mar)"),
  # nunca "2026-01" ni "2026-T1". En español quemado, como FALLBACK_ETIQUETA.
  NOMBRES_MES = %w[Enero Febrero Marzo Abril Mayo Junio Julio Agosto Septiembre Octubre Noviembre Diciembre].freeze

  def etiqueta_periodo(periodo)
    _anio, numero = periodo.split('-')
    return NOMBRES_MES[numero.to_i - 1] unless numero.start_with?('T')

    primer_mes = (numero.delete('T').to_i - 1) * 3
    "#{numero} (#{NOMBRES_MES[primer_mes][0, 3]}–#{NOMBRES_MES[primer_mes + 2][0, 3]})"
  end

  # IND-25: las matrices de Garantias (e IND-26, la de PQR) como en pantalla --
  # solo los trimestres con datos y la fila Total.
  MATRICES_GARANTIAS = { 'motivo_por_trimestre' => :motivo, 'detalle_por_trimestre' => :detalle }.freeze

  def filas_matriz(datos, campo, seccion)
    registros = datos[seccion.to_sym]
    sumas = %i[t1 t2 t3 t4 total].index_with { |clave| registros.sum { |f| f[clave] } }
    columnas = sumas.select { |_clave, suma| suma.positive? }.keys | [:total]
    filas = registros.map { |f| [f[campo] || FALLBACK_ETIQUETA["por_#{campo}"], *f.values_at(*columnas)] }
    encabezados = [campo.to_s.capitalize, *columnas.map { |clave| clave == :total ? 'Total' : clave.to_s.upcase }]
    [encabezados, filas + [['Total', *sumas.values_at(*columnas)]]]
  end

  def filas_centro(registros)
    filas = registros.map { |f| [f[:etiqueta] || FALLBACK_ETIQUETA['por_tienda'], f[:cantidad], f[:facturas], f[:ratio]] }
    [%w[Tienda Garantías Facturas Ratio], filas]
  end

  # IND-28: las columnas de cada tabla de la pestaña Devoluciones. "Dev./Fact. %"
  # y "Part. Dev. %" por la misma razon que "Resp. %" (CSVSafe).
  COLUMNAS_DEVOLUCIONES = {
    'mensual' => { 'Mes' => :periodo, 'Devoluciones' => :cantidad, 'Valor facturación' => :valor_facturacion,
                   'Valor devuelto' => :valor_devuelto, 'Dev./Fact. %' => :pct_dev_fact, 'Promedio' => :promedio },
    'por_tienda' => { 'Tienda' => :etiqueta, 'Devoluciones' => :cantidad, 'Valor facturación' => :valor_facturacion,
                      'Valor devuelto' => :valor_devuelto, 'Dev./Fact. %' => :pct_dev_fact, 'Part. Dev. %' => :pct_participacion },
    'por_motivo' => { 'Motivo' => :etiqueta, 'Cantidad' => :cantidad, 'Valor total' => :valor_total, 'Total %' => :pct_total }
  }.freeze

  def filas_devoluciones(datos, seccion)
    return filas_matriz(datos, :motivo, seccion) if seccion == 'motivo_por_trimestre'

    columnas = COLUMNAS_DEVOLUCIONES.fetch(seccion)
    filas = datos[seccion.to_sym].map do |f|
      fila = f.values_at(*columnas.values)
      primera = seccion == 'mensual' ? etiqueta_periodo(f[:periodo]) : f[:etiqueta] || FALLBACK_ETIQUETA[seccion]
      [primera, *fila.drop(1)]
    end
    [columnas.keys, filas]
  end

  # IND-26: las columnas de la tabla en pantalla (Mes, Total, Respondidas,
  # Pendientes, % Resp.) y la matriz de motivos como la de Garantias. "Resp. %"
  # porque CSVSafe neutraliza las celdas que empiezan con %.
  def filas_pqr(datos, seccion)
    case seccion
    when 'mensual', 'trimestral'
      periodo_encabezado = seccion == 'mensual' ? 'Mes' : 'Trimestre'
      filas = datos[seccion.to_sym].map do |f|
        [etiqueta_periodo(f[:periodo]), *f.values_at(:cantidad, :respondidas, :pendientes, :pct_respondidas)]
      end
      [[periodo_encabezado, 'Total', 'Respondidas', 'Pendientes', 'Resp. %'], filas]
    when 'motivo_por_trimestre'
      filas_matriz(datos, :motivo, seccion)
    else
      filas_etiqueta_cantidad(datos[seccion.to_sym], seccion)
    end
  end

  def filas_etiqueta_cantidad(registros, seccion)
    filas = registros.map { |f| [f[:etiqueta] || FALLBACK_ETIQUETA[seccion], f[:cantidad]] }
    [%w[Etiqueta Cantidad], filas]
  end

  # BOM + ';' para que el Excel en español de Colombia abra tildes y columnas
  # sin pedir el asistente de importacion (su separador de columnas regional
  # es ';', no ',', porque la coma ya es el separador decimal).
  def enviar_csv(nombre, encabezados, filas)
    csv = CSVSafe.generate(col_sep: ';') do |tabla|
      tabla << encabezados
      filas.each { |fila| tabla << fila.map { |valor| formatear_csv(valor) } }
    end
    bom = "\xEF\xBB\xBF"
    nombre_archivo = "#{nombre}-#{Date.current.strftime('%Y-%m')}.csv"
    send_data "#{bom}#{csv}", filename: nombre_archivo, type: 'text/csv'
  end

  # Los porcentajes (cuando IND-03 los sume) deben salir con coma decimal,
  # como espera el Excel en español -- un punto decimal se leeria como
  # separador de miles y da un numero 1000x mas grande al abrir.
  def formatear_csv(valor)
    valor.is_a?(Float) ? valor.to_s.tr('.', ',') : valor
  end
end
