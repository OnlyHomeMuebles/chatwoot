# frozen_string_literal: true

require 'csv'

# MIG-02 (Pieza 2, capa 1): lee el CSV CRUDO del DataGrid 85 tal como lo descarga
# el CRM anterior y aplica las reglas de limpieza de MIG-01, SIN tocar la base de
# datos. Devuelve los casos agrupados por consecutivo (una fila del CSV = un
# producto) con sus valores ya limpios (todavía como NOMBRES; el mapeo a códigos de
# catálogo lo hace ImportarGarantias en la capa de escritura), más el detalle de
# cada ajuste aplicado, para que el reporte de la simulación lo muestre por caso.
#
# Es puro a propósito: toda la limpieza se prueba con un CSV de muestra sin BD.
class Helic3::Migracion::LectorDataGrid
  # columna del DataGrid (normalizada: sin tildes, minúsculas) => clave interna.
  COLUMNAS = {
    'consecutivo' => :consecutivo,
    'fecha de creacion' => :fecha_creacion,
    'prioridad' => :prioridad,
    'centros de operacion' => :centro_operacion,
    'etapa del caso' => :etapa_caso,
    'proceso pqr' => :proceso,
    'motivo' => :motivo,
    'detalle tipificado' => :detalle,
    'telefono de contacto' => :telefono,
    'fecha de finalizacion' => :fecha_finalizacion,
    'productos' => :producto,
    'seguimiento u/o observaciones' => :observaciones,
    'identificacion' => :cedula,
    'nombre del cliente' => :nombre,
    'apellido del cliente' => :apellido,
    'correo electronico' => :correo,
    'direccion' => :direccion,
    'factura / pedido / orden de compra' => :factura_manual,
    'nro factura' => :factura_numero,
    'ciudad' => :ciudad,
    'fecha ultima compra' => :fecha_compra,
    'tipo identificacion' => :tipo_identificacion
  }.freeze

  MOTIVO_POR_DEFECTO = 'Calidad - Producto Comprado'
  PROCESO_SIN_PROCESO = 'PQR FINALIZADA'
  PRODUCTO_SIN_REGISTRO = 'Producto no registrado en la migración'
  # dígitos de un número completo en Colombia (celular o fijo con indicativo)
  DIGITOS_TELEFONO = 10

  # Casos puntuales de MIG-01: el CSV los trae mal y el área confirmó su estado real.
  # Se aplican ANTES de las reglas generales, cada uno con su ajuste en el reporte.
  CORRECCIONES = {
    2927 => { cambios: { etapa_caso: 'Solucionado', proceso: PROCESO_SIN_PROCESO, fecha_finalizacion: '04/11/2026' },
              ajuste: 'corrección MIG-01: cerrada en Garantía Finalizada el 04/11/2026' },
    2976 => { cambios: { etapa_caso: 'Solucionado', proceso: PROCESO_SIN_PROCESO, fecha_finalizacion: '26/11/2026' },
              ajuste: 'corrección MIG-01: cerrada en Garantía Finalizada el 26/11/2026' },
    3249 => { cambios: { proceso: 'RECOLECCION' },
              ajuste: 'corrección MIG-01: abierta en Recolección' }
  }.freeze

  def self.leer(csv_texto)
    new(csv_texto).leer
  end

  def initialize(csv_texto)
    @csv_texto = csv_texto.to_s
  end

  def leer
    tabla = CSV.parse(@csv_texto, headers: true)
    faltantes = columnas_faltantes(tabla.headers)
    return { columnas_ok: false, columnas_faltantes: faltantes, casos: [], excluidos: [] } if faltantes.any?

    # mapa header-original => clave interna, una sola vez (no por cada fila)
    @mapa_headers = tabla.headers.each_with_object({}) do |header, mapa|
      clave = COLUMNAS[normalizar(header)]
      mapa[header] = clave if clave
    end
    filas = tabla.map { |fila| limpiar_fila(fila) }
    filas = sin_duplicados(filas)
    casos = agrupar_por_consecutivo(filas)

    casos_ok, excluidos = casos.partition { |caso| !caso_de_prueba?(caso) }
    casos_ok.each do |caso|
      aplicar_correccion!(caso)
      aplicar_reglas!(caso)
    end

    { columnas_ok: true, columnas_faltantes: [],
      casos: casos_ok, excluidos: excluidos,
      resumen: { filas: tabla.size, casos: casos_ok.size, excluidos: excluidos.size } }
  end

  private

  # --- columnas ---

  def columnas_faltantes(headers)
    presentes = Array(headers).map { |h| normalizar(h) }
    COLUMNAS.keys - presentes
  end

  # --- limpieza de una fila ---

  def limpiar_fila(fila)
    datos = {}
    @mapa_headers.each { |header, clave| datos[clave] = celda(fila[header]) }
    datos[:cedula] = sin_espacios(datos[:cedula])
    datos[:telefono] = limpiar_telefono(datos[:telefono])
    datos[:correo] = limpiar_correo(datos[:correo])
    datos[:cruda] = fila.fields.map(&:to_s) # para detectar duplicados exactos
    datos
  end

  # trim; "--" y vacío => nil
  def celda(valor)
    texto = valor.to_s.strip
    return nil if texto.empty? || texto == '--'

    texto
  end

  def sin_espacios(texto)
    texto&.gsub(/\s+/, '')
  end

  # Teléfono (regla 2.1). Junta los grupos de dígitos en orden y cuenta un número cada vez
  # que se completan 10 dígitos (celular o fijo nuevo). Así "300 1234567" y "(606) 7451234"
  # quedan como un solo número, y dos números completos en la misma celda se separan
  # con " - ". Un grupo que ya trae 10 dígitos es un número completo: no se pega a lo
  # anterior (p. ej. "7511547 3118787539", fijo viejo + celular). Dos o más celulares
  # escritos sin separación (20, 30 dígitos) se parten de a 10. Lo que sobra al final
  # (un fijo viejo de 7 dígitos, o un número incompleto) se guarda tal cual. Si no hay
  # ningún dígito, se deja el texto como vino.
  def limpiar_telefono(texto)
    return nil if texto.blank?

    grupos = texto.sub(/\A\s*\+57[\s-]*/, '').scan(/\d+/).flat_map { |g| numeros_pegados(g) }
    return texto.strip if grupos.empty?

    numeros = []
    grupos.each do |grupo|
      numeros << +'' if numero_nuevo?(numeros.last, grupo)
      numeros.last << grupo
    end
    numeros.join(' - ')
  end

  # el grupo empieza un número aparte si no hay uno en curso, si el que va ya está
  # completo, o si el grupo mismo ya es un número completo.
  def numero_nuevo?(actual, grupo)
    actual.nil? || actual.length >= DIGITOS_TELEFONO || grupo.length >= DIGITOS_TELEFONO
  end

  # "30012345673109876543" (20 dígitos) son dos celulares pegados → se parten de a 10.
  def numeros_pegados(grupo)
    return [grupo] unless grupo.length > DIGITOS_TELEFONO && (grupo.length % DIGITOS_TELEFONO).zero?

    grupo.scan(/\d{#{DIGITOS_TELEFONO}}/o)
  end

  # Correo (regla 2.2): si la celda trae el mismo correo repetido, se deja uno solo; si
  # trae varios distintos (o algo raro), se deja tal cual.
  def limpiar_correo(texto)
    return nil if texto.blank?

    correos = texto.split(/[\s,;]+/).reject(&:blank?).uniq
    correos.one? ? correos.first : texto.strip
  end

  # --- duplicados exactos ---

  def sin_duplicados(filas)
    vistas = {}
    filas.reject do |fila|
      llave = fila[:cruda]
      if vistas[llave]
        true
      else
        vistas[llave] = true
        false
      end
    end
  end

  # --- agrupar por consecutivo (una fila = un producto) ---

  def agrupar_por_consecutivo(filas)
    filas.group_by { |fila| fila[:consecutivo] }.map do |consecutivo, grupo|
      base = grupo.first
      {
        consecutivo: consecutivo.to_i,
        fecha_creacion: base[:fecha_creacion],
        prioridad: base[:prioridad],
        centro_operacion: base[:centro_operacion],
        etapa_caso: base[:etapa_caso],
        proceso: base[:proceso],
        motivo: base[:motivo],
        observaciones: base[:observaciones],
        cedula: base[:cedula],
        cliente_nombre: [base[:nombre], base[:apellido]].compact.join(' ').presence,
        telefono: base[:telefono],
        correo: base[:correo],
        direccion: base[:direccion],
        ciudad: base[:ciudad],
        factura_numero: base[:factura_numero],
        fecha_compra: base[:fecha_compra],
        tipo_identificacion: base[:tipo_identificacion],
        fecha_finalizacion: base[:fecha_finalizacion],
        productos: grupo.map { |fila| { nombre: fila[:producto], detalle: fila[:detalle] } },
        ajustes: []
      }
    end
  end

  # --- reglas de MIG-01 ---

  def caso_de_prueba?(caso)
    caso[:observaciones].to_s.strip.upcase.start_with?('PRUEBA')
  end

  def aplicar_correccion!(caso)
    correccion = CORRECCIONES[caso[:consecutivo]]
    return unless correccion

    caso.merge!(correccion[:cambios])
    caso[:ajustes] << correccion[:ajuste]
  end

  def aplicar_reglas!(caso)
    if caso[:motivo].blank?
      caso[:motivo] = MOTIVO_POR_DEFECTO
      caso[:ajustes] << "motivo vacío → #{MOTIVO_POR_DEFECTO}"
    end

    resolver_estado!(caso)

    if caso[:cerrada] && caso[:proceso].blank?
      caso[:proceso] = PROCESO_SIN_PROCESO
      caso[:ajustes] << "solucionado sin proceso → #{PROCESO_SIN_PROCESO}"
    end

    caso[:productos].each do |producto|
      next if producto[:nombre].present?

      producto[:nombre] = PRODUCTO_SIN_REGISTRO
      caso[:ajustes] << "producto vacío → #{PRODUCTO_SIN_REGISTRO}"
    end
  end

  # Estado final del caso (regla única de MIG-01, revisión de Jhan): abierta = Nuevo
  # o (En gestión SIN fecha de finalización); todo lo demás cierra. Marca caso[:cerrada]
  # (lo leen Catalogos e ImportarGarantias) y caso[:nuevo] (los Nuevos se aceptan abiertos
  # aunque no traigan proceso). El cierre calculado de un Solucionado sin fecha lo pone el
  # importador, que tiene el plazo del catálogo.
  def resolver_estado!(caso)
    etapa = normalizar(caso[:etapa_caso])
    tiene_fecha = caso[:fecha_finalizacion].present?

    if etapa == 'nuevo'
      caso[:ajustes] << 'etapa Nuevo → Gestión'
      if tiene_fecha
        caso[:fecha_finalizacion] = nil
        caso[:ajustes] << 'Nuevo traía fecha de finalización: se dejó abierta (revisar)'
      end
    elsif etapa == 'en gestion' && tiene_fecha
      caso[:ajustes] << 'En gestión con fecha → cerrada en Garantía Finalizada'
    elsif etapa != 'en gestion' && !tiene_fecha
      caso[:ajustes] << 'Solucionado sin fecha → cierre calculado'
    end

    caso[:nuevo] = Helic3::Migracion::Reglas.nuevo?(caso)
    caso[:cerrada] = !Helic3::Migracion::Reglas.abierta?(caso)
  end

  # sin tildes, minúsculas, espacios colapsados
  def normalizar(texto)
    texto.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, '').downcase.strip.gsub(/\s+/, ' ')
  end
end
