# frozen_string_literal: true

# FMT-02: valida un .docx subido, lo convierte a .fodt, verifica sus marcadores contra
# el diccionario y crea la plantilla en 'borrador' con la version siguiente. Devuelve un
# Resultado que el controlador traduce a 201 o 422. FMT-10: un rechazo trae su motivo
# (archivo, ilegible, tiempo_agotado, marcadores) para que la pantalla diga la causa real.
class Helic3::Formatos::SubirPlantilla
  # :exito (no :ok?): un miembro de Struct no puede terminar en '?'. El metodo ok? lo expone.
  Resultado = Struct.new(:exito, :plantilla, :errores, :advertencias, :motivo, keyword_init: true) do
    def ok? = exito
  end

  FIRMA_DOCX = "PK\x03\x04".b
  TIPO_DOCX = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'

  def self.call(formato:, archivo:, user:)
    new(formato, archivo, user).call
  end

  def initialize(formato, archivo, user)
    @formato = formato
    @archivo = archivo
    @user = user
  end

  def call
    error = validar_archivo
    return fallo([error], 'archivo') if error

    bytes = @archivo.read
    fodt = Helic3::Formatos::Conversor.a_fodt(bytes)
    marcadores = Helic3::Formatos::LlenarPlantilla.marcadores_de(fodt)
    desconocidos = marcadores.reject { |marcador| Helic3::Formatos::Marcadores.conocido?(marcador) }
    return fallo(mensajes_desconocidos(desconocidos), 'marcadores') if desconocidos.any?

    crear(bytes, fodt, marcadores)
  rescue Helic3::Formatos::Conversor::TiempoAgotado
    fallo(['la conversión del archivo tardó demasiado; vuelve a intentarlo en un momento'], 'tiempo_agotado')
  rescue Helic3::Formatos::Conversor::Error
    fallo(['no se pudo leer el archivo'], 'ilegible')
  end

  private

  # extension .docx Y cabecera de bytes PK (un .docx es un zip) + tope de tamano.
  def validar_archivo
    # cacería #5: sin archivo (o con algo que no es un archivo subido) daria
    # NoMethodError -> 500 al llamar original_filename; se devuelve 422 legible.
    return 'falta el archivo' unless @archivo.respond_to?(:original_filename)
    return 'solo se aceptan archivos .docx' unless @archivo.original_filename.to_s.downcase.end_with?('.docx')
    return 'el archivo no es un .docx válido' unless cabecera_docx?
    return "el archivo supera #{max_mb} MB" if @archivo.size.to_i > max_mb * 1_000_000

    nil
  end

  def cabecera_docx?
    cabecera = @archivo.read(4)
    @archivo.rewind
    cabecera == FIRMA_DOCX
  end

  def max_mb
    ENV.fetch('HELIC3_PLANTILLA_MAX_MB', '10').to_i
  end

  def crear(bytes, fodt, marcadores)
    plantilla = @formato.plantillas.new(
      account: @formato.account, version: siguiente_version, estado: 'borrador',
      marcadores: marcadores, subido_por_id: @user&.id, subido_por_nombre: @user&.name
    )
    plantilla.original.attach(io: StringIO.new(bytes), filename: @archivo.original_filename, content_type: TIPO_DOCX)
    plantilla.fodt.attach(io: StringIO.new(fodt), filename: 'plantilla.fodt', content_type: 'text/xml')
    guardar_reemplazando_borrador(plantilla)
    Resultado.new(exito: true, plantilla: plantilla, errores: [],
                  advertencias: marcadores.empty? ? ['la plantilla no tiene marcadores'] : [])
  end

  # FMT-11: la version nueva reemplaza al borrador anterior (antes quedaba uno oculto
  # que la pantalla no dejaba descartar). Solo se llega aqui si la conversion salio
  # bien, asi que un fallo conserva el borrador anterior. El lock sobre el formato
  # serializa dos subidas a la vez: sin el, cada una borraria el borrador de la otra.
  def guardar_reemplazando_borrador(plantilla)
    @formato.with_lock do
      plantilla.save!
      @formato.plantillas.where(estado: 'borrador').where.not(id: plantilla.id).find_each(&:destroy!)
    end
  end

  def siguiente_version
    (@formato.plantillas.maximum(:version) || 0) + 1
  end

  # sugiere el marcador mas cercano con DidYouMean (libreria estandar).
  def mensajes_desconocidos(desconocidos)
    corrector = DidYouMean::SpellChecker.new(dictionary: Helic3::Formatos::Marcadores.nombres)
    desconocidos.map do |marcador|
      sugerencia = corrector.correct(marcador).first
      sugerencia ? "{{#{marcador}}} no existe; ¿quisiste decir {{#{sugerencia}}}?" : "{{#{marcador}}} no existe"
    end
  end

  def fallo(errores, motivo)
    Resultado.new(exito: false, plantilla: nil, errores: errores, advertencias: [], motivo: motivo)
  end
end
