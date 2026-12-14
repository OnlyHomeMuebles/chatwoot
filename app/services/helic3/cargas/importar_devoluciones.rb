# IND-27: el Excel de devoluciones de dinero de Pedro ("lo unico que el va a
# cargar son devoluciones", Karen 26-nov), en helic3_devoluciones_dinero.
#
# - Columnas: NOMBRE, VALOR DE DEVOLUCION, MES DE DEVOLUCION, MES DE
#   FACTURACION, TIENDA, MOTIVO (sin tildes ni mayusculas de por medio).
# - El encabezado no siempre esta en la primera fila: se busca en las primeras
#   15, la que mas columnas requeridas tenga; lo de arriba (titulos) se salta.
# - El archivo no trae llave ni año: el año sale del selector de la carga
#   (carga.anio). "Sobrescribir" reemplaza los meses de ese año que trae el
#   archivo; "Anexar" omite las filas identicas a una ya cargada.
# - La tienda pasa por helic3_centro_operacion_alias ("CALI SUR" -> "OM CALI
#   SUR"); las que no casan con ninguna tienda de las facturas quedan listadas
#   en carga.tiendas_sin_casar.
#
# Mismos formatos que facturas (.xlsx/.csv/.txt, lectura en
# Helic3::Cargas::ImportarFacturas) y el mismo flujo: validar -> carga -> job.
class Helic3::Cargas::ImportarDevoluciones
  COLUMNAS_REQUERIDAS = ['NOMBRE', 'VALOR DE DEVOLUCION', 'MES DE DEVOLUCION', 'MES DE FACTURACION', 'TIENDA',
                         'MOTIVO'].freeze
  FILAS_PARA_ENCABEZADO = 15
  MESES = %w[enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre].freeze
  LECTOR = Helic3::Cargas::ImportarFacturas
  COLUMNAS_COMPARADAS = %i[nombre valor mes_devolucion mes_facturacion tienda motivo].freeze

  # Lo que la pantalla muestra antes de procesar (POST cargas/validar).
  def self.validar(archivo)
    tabla = tabla_de(LECTOR.texto_de(archivo.read, archivo.original_filename))
    faltantes = tabla.faltantes
    {
      registros: tabla.filas.size,
      faltantes: faltantes,
      encontradas: COLUMNAS_REQUERIDAS - faltantes,
      cabecera: tabla.encabezado.compact.first(LECTOR::CABECERA_VISIBLE)
    }
  end

  # Antes de crear la carga: si faltan columnas, se avisa ya. Devuelve el texto
  # CSV que se guarda como archivo de la carga.
  def self.verificar_columnas!(archivo)
    contenido = LECTOR.texto_de(archivo.read, archivo.original_filename)
    faltantes = tabla_de(contenido).faltantes
    raise LECTOR::ColumnasFaltantes, "faltan las columnas: #{faltantes.join(', ')}" if faltantes.any?

    contenido
  ensure
    archivo.rewind
  end

  def self.tabla_de(contenido)
    Helic3::Cargas::TablaConEncabezado.new(contenido, columnas: COLUMNAS_REQUERIDAS, filas_para_encabezado: FILAS_PARA_ENCABEZADO)
  end

  # "Marzo", "MARZO 2026", "mar", "3", "03" o una fecha ISO (la del .xlsx) -> 3.
  def self.parsear_mes(valor)
    texto = Helic3::Bandeja::Texto.sin_tildes(valor.to_s.squish)
    return texto[5, 2].to_i if texto.match?(/\A\d{4}-\d{2}-\d{2}/)
    return texto.to_i if texto.match?(/\A\d{1,2}\z/) && texto.to_i.between?(1, 12)

    palabra = texto[/[a-z]+/].to_s.sub(/\Aset(iembre)?/, 'sep')
    return nil if palabra.length < 3

    MESES.index { |mes| mes.start_with?(palabra) }&.next
  end

  def self.call(carga:)
    new(carga: carga).call
  end

  def initialize(carga:)
    @carga = carga
    @account = carga.account
  end

  def call
    tabla = self.class.tabla_de(LECTOR.decodificar(carga.archivo.download))
    raise LECTOR::ColumnasFaltantes, "faltan las columnas: #{tabla.faltantes.join(', ')}" if tabla.faltantes.any?

    procesar!(tabla)
    carga.update!(estado: 'completado')
    carga
  rescue StandardError => e
    carga.update!(estado: 'fallido', errores: carga.errores + [{ 'fila' => nil, 'error' => e.message }])
    raise
  end

  private

  attr_reader :carga, :account

  def procesar!(tabla)
    errores = []
    validas = []
    tabla.filas.each do |numero_fila, fila|
      atributos = atributos_de(fila)
      atributos ? validas << atributos : errores << { 'fila' => numero_fila, 'error' => 'valor o mes de devolucion ilegible' }
    end
    nuevas = carga.modo == 'anexar' ? sin_repetidas(validas) : validas
    guardar!(nuevas, validas)
    carga.update!(filas_leidas: tabla.filas.size, filas_insertadas: nuevas.size, filas_omitidas: tabla.filas.size - nuevas.size,
                  errores: errores, tiendas_sin_casar: tiendas_sin_casar(tabla))
  end

  def atributos_de(fila)
    valor = LECTOR.parsear_valor(fila['VALOR DE DEVOLUCION'].to_s.gsub(/[$\s]/, ''))
    mes_devolucion = self.class.parsear_mes(fila['MES DE DEVOLUCION'])
    return nil if valor.nil? || mes_devolucion.nil?

    { account_id: account.id, carga_id: carga.id, anio: carga.anio, valor: valor, mes_devolucion: mes_devolucion,
      **descriptivos(fila) }
  end

  # Las columnas que pueden venir vacias.
  def descriptivos(fila)
    {
      mes_facturacion: self.class.parsear_mes(fila['MES DE FACTURACION']), tienda: tienda_de(fila['TIENDA']),
      nombre: fila['NOMBRE'].to_s.squish.presence, motivo: fila['MOTIVO'].to_s.squish.presence
    }
  end

  def tienda_de(texto)
    nombre = texto.to_s.squish.presence
    nombre && alias_tiendas.fetch(Helic3::Indicadores::CentrosGarantias.clave_de(nombre), nombre)
  end

  def alias_tiendas
    @alias_tiendas ||= Helic3::CentroOperacionAlias.mapa(account)
  end

  # Anexar: una fila identica a una ya cargada (mismo año y columnas) se omite.
  def sin_repetidas(validas)
    existentes = Helic3::DevolucionDinero.where(account: account, anio: carga.anio)
                                         .pluck(*COLUMNAS_COMPARADAS).to_set
    validas.reject { |atributos| existentes.include?(atributos.values_at(*COLUMNAS_COMPARADAS)) }
  end

  # Sobrescribir: los meses de ese año que trae el archivo se reemplazan
  # completos; los demas meses quedan como estaban.
  # rubocop:disable Rails/SkipsModelValidations -- cada fila ya paso por atributos_de, que valida valor y mes
  def guardar!(nuevas, validas)
    Helic3::DevolucionDinero.transaction do
      if carga.modo == 'sobrescribir'
        Helic3::DevolucionDinero.where(account: account, anio: carga.anio,
                                       mes_devolucion: validas.pluck(:mes_devolucion).uniq).delete_all
      end
      Helic3::DevolucionDinero.insert_all(nuevas, record_timestamps: true) if nuevas.any?
    end
  end
  # rubocop:enable Rails/SkipsModelValidations

  # Tiendas del archivo que, con su alias, no aparecen en ninguna factura.
  def tiendas_sin_casar(tabla)
    claves_facturas = Helic3::FacturaVenta.where(account: account).distinct.pluck(:centro_operacion)
                                          .to_set { |nombre| Helic3::Indicadores::CentrosGarantias.clave_de(nombre) }
    tabla.filas.filter_map { |_numero, fila| fila['TIENDA'].to_s.squish.presence }.uniq.sort.reject do |tienda|
      claves_facturas.include?(Helic3::Indicadores::CentrosGarantias.clave_de(tienda_de(tienda)))
    end
  end
end
