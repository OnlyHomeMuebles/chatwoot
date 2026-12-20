# frozen_string_literal: true

# FMT-04: genera un formato desde el expediente. Exige garantia, un item de esa
# garantia y una plantilla ACTIVA del formato; llena con los datos reales del
# caso y, con la MISMA VistaPrevia de FMT-02, lo convierte a Word (.docx) para que
# Karen pueda corregirlo si hay un error (decision de negocio). La vista previa
# sigue en PDF (se ve en el navegador). Deja un Helic3::Documento clase 'formato'.
# Nada se sobrescribe: cada llamada es una generacion nueva, numerada por
# (garantia, formato, item), porque la anterior puede estar firmada en papel.
class Helic3::Formatos::Generar
  # el controller la traduce a 422: el caso no esta listo para generar.
  Error = Class.new(StandardError)

  def self.call(ticket:, item:, formato:, user:, productos: Helic3::Formatos::Productos.new([]))
    new(ticket, item, formato, user, productos).call
  end

  def initialize(ticket, item, formato, user, productos = Helic3::Formatos::Productos.new([]))
    @ticket = ticket
    @item = item
    @formato = formato
    @user = user
    @productos = productos
  end

  def call
    validar!
    # el documento se arma FUERA del lock: LibreOffice es lento y no debe bloquear la
    # garantia durante la conversion. Se le pasa lo que el operador escribio en el modal.
    salida = Helic3::Formatos::VistaPrevia.call(plantilla: plantilla, item: @item, user: @user,
                                                formato: :docx, productos: @productos)
    # N2 (revision Jhan #116): el numero de generacion (count + 1) y el guardado van
    # DENTRO de un lock sobre la garantia (SELECT ... FOR UPDATE). Asi dos clics
    # rapidos se serializan y no repiten el numero (1, 2, ...), no dos veces 1.
    # reload limpia el display_id que el trigger deja marcado como "cambiado"
    # (load_attributes_created_by_db_triggers); si no, with_lock lo rechaza.
    garantia.reload
    garantia.with_lock do
      plantilla_sigue_vigente!
      numero = generacion
      documento = crear_documento(salida, numero)
      registrar_evento(documento, numero)
      documento
    end
  end

  private

  # la garantia es la del item (el item cuelga de una garantia que cuelga del
  # ticket); se valida que todo pertenezca al mismo expediente.
  def garantia
    @garantia ||= @item&.garantia
  end

  def plantilla
    @plantilla ||= @formato.plantillas.activa.first
  end

  # FMT-11: activar borra la version anterior si nunca se uso. Si eso paso mientras
  # LibreOffice convertia, no se guarda un documento que apunte a una version borrada.
  # FOR SHARE mantiene la fila hasta el commit: ActivarPlantilla espera y al recontar
  # ve este documento, asi que la conserva como retirada.
  def plantilla_sigue_vigente!
    return if Helic3::PlantillaFormato.lock('FOR SHARE').exists?(id: plantilla.id)

    raise Error, 'la plantilla del formato cambió mientras se generaba; vuelve a intentarlo'
  end

  def validar!
    # un formato desactivado no se genera (revision Jhan #117): aunque tenga una
    # plantilla activa, Karen lo retiro a proposito.
    raise Error, 'el formato esta desactivado' unless @formato.activo
    raise Error, 'el item no pertenece a una garantia de este expediente' if garantia.nil? || garantia.ticket_id != @ticket.id
    raise Error, 'el formato no tiene una plantilla activa' if plantilla.nil?

    validar_productos! if usa_productos?
  end

  # FMT-08: si la plantilla usa algun marcador editable, el operador debe armar al
  # menos un elemento (max 20) y llenar todas las casillas de cada fila. La vista
  # previa si permite casillas vacias; esto solo bloquea al generar.
  def validar_productos!
    raise Error, 'agregue al menos un elemento' if @productos.vacia?
    raise Error, "máximo #{Helic3::Formatos::Productos::MAXIMO} elementos por formato" if @productos.excede?

    faltan = @productos.vacios(plantilla.marcadores)
    raise Error, "falta completar: #{faltan.join(', ')}" if faltan.any?
  end

  # la plantilla pide al operador llenar algo si usa al menos un marcador editable
  # (PRODUCTO*); si no, es un formato sin elementos y se genera sin filas.
  def usa_productos?
    Array(plantilla.marcadores).any? { |marcador| Helic3::Formatos::Marcadores.editable?(marcador) }
  end

  # datos resueltos CON lo que el operador escribio (los de producto, unidos por coma):
  # es lo que sale en los parrafos con texto propio, el titulo y la metadata valores.
  def datos
    @datos ||= Helic3::Formatos::DatosDelFormato.call(item: @item, user: @user, productos: @productos)
  end

  # numero de generacion por garantia + formato + item: cada documento es nuevo,
  # nunca se pisa el anterior. Se cuenta sobre la instantanea en metadata.
  def generacion
    previos = @ticket.documentos.where(clase: 'formato', garantia_id: garantia.id)
                     .where("metadata ->> 'codigo_formato' = ? AND metadata ->> 'item_id' = ?",
                            @formato.codigo, @item.id.to_s)
    previos.count + 1
  end

  def crear_documento(salida, numero)
    documento = @ticket.documentos.build(
      account: @ticket.account, garantia: garantia, clase: 'formato', origen: 'operador',
      remitente_user: @user, remitente_nombre: @user&.name, ocurrido_at: Time.current,
      titulo: titulo(numero), metadata: metadata(numero)
    )
    # el archivo se adjunta ANTES de guardar: el modelo exige exactamente una
    # procedencia (validate_una_procedencia) y sin archivo attached? fallaria.
    # el tipo (mime/extension) lo dicta VistaPrevia, hoy .docx.
    documento.archivo.attach(io: StringIO.new(salida[:bytes]),
                             filename: nombre_archivo(numero, salida[:extension]),
                             content_type: salida[:tipo_mime])
    documento.save!
    documento
  end

  def titulo(numero)
    # el titulo usa el nombre que SALIO en el documento (puede venir del modal, unido
    # por coma si hay varios elementos); se recorta para no desbordar la lista.
    "#{@formato.nombre} · #{garantia.numero_radicado} · #{datos['PRODUCTO'].truncate(80)} · generación #{numero}"
  end

  def nombre_archivo(numero, extension)
    "formato-#{@formato.codigo}-#{garantia.numero_radicado}-#{numero}.#{extension}"
  end

  # metadata sostiene ante la SIC QUE se imprimio y con QUE version; los valores
  # son la instantanea exacta de lo impreso (no se recalcula al abrir el documento).
  def metadata(numero)
    {
      codigo_formato: @formato.codigo,
      plantilla_id: plantilla.id,
      plantilla_version: plantilla.version,
      item_id: @item.id,
      generacion: numero,
      valores: datos,
      # que escribio el operador en el modal (unido por coma), vs lo que salio de la PQR.
      valores_editados: @productos.unidos,
      # FMT-08: las filas tal cual salieron, en orden (para reabrir el modal y constancia).
      productos: @productos.filas
    }
  end

  def registrar_evento(documento, numero)
    Helic3::Evento.registrar!(
      ticket: @ticket, tipo: 'formato_generado', origen: :humano, actor: @user, garantia: garantia,
      payload: { formato: @formato.codigo, plantilla_version: plantilla.version,
                 item_id: @item.id, documento_id: documento.id, generacion: numero }
    )
  end
end
