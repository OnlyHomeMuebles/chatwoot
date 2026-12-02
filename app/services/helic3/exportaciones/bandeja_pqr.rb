# Exportacion de la bandeja de PQR (BAN-04): el CSV de los expedientes que
# coinciden con la vista (el controlador ya aplico filtros y orden), con una fila
# por producto, como el DataGrid del CRM anterior. Los productos salen de la
# garantia; si no hay, de la devolucion; si tampoco, de la ficha; y si la ficha no
# tiene productos, una sola fila. Los datos del expediente se repiten en cada fila
# y el Radicado permite agrupar en Excel.
#
# Mismo formato que Indicadores (enviar_csv): CSVSafe, ';' y BOM, para que el
# Excel en espanol lo abra con doble clic.
class Helic3::Exportaciones::BandejaPqr
  # Encabezado => valor de la fila, en el orden del archivo.
  COLUMNAS = {
    'Radicado' => ->(f) { f.ticket.numero_radicado },
    'Fecha de radicación' => ->(f) { f.fecha_hora(f.ticket.radicada_at) },
    'Origen' => ->(f) { f.origen },
    'Canal' => ->(f) { f.ticket.conversation&.inbox&.name },
    'Categoría' => ->(f) { f.ticket.categoria&.nombre },
    'Tipo' => ->(f) { f.ticket.tipo&.nombre },
    'Motivo PQR' => ->(f) { f.ticket.motivo_pqr&.nombre },
    'Prioridad' => ->(f) { f.ticket.pqrs_prioridad },
    'Etapa PQR' => ->(f) { f.ticket.etapa&.nombre },
    'Resultado' => ->(f) { f.ticket.resultado&.nombre },
    'Responsable' => ->(f) { f.ticket.assignee&.name },
    'Vencimiento PQR' => ->(f) { f.fecha(f.ticket.plazo_respuesta_vence_at) },
    'Fecha de respuesta' => ->(f) { f.fecha_hora(f.ticket.respondida_at) },
    'Fecha de cierre PQR' => ->(f) { f.fecha_hora(f.ticket.cerrada_at) },
    'Estado del plazo' => ->(f) { f.estado_del_plazo },
    'Observación de radicación' => ->(f) { f.ticket.description },
    # Cliente, telefono y correo: primero la ficha y, si no, el contacto de la
    # conversacion (mismo orden que Ticket#correo_cliente).
    'Cliente' => ->(f) { f.datos&.cliente_nombre.presence || f.contacto&.name },
    'Tipo de identificación' => ->(f) { f.metadata['tipo_identificacion'] },
    'Identificación' => ->(f) { f.datos&.cedula },
    'Teléfono' => ->(f) { f.datos&.cliente_telefono.presence || f.contacto&.phone_number },
    'Correo' => ->(f) { f.datos&.cliente_email.presence || f.contacto&.email },
    'Dirección' => ->(f) { f.datos&.direccion },
    'Ciudad' => ->(f) { f.datos&.ciudad },
    'Número de factura' => ->(f) { f.datos&.factura_numero },
    'Fecha de compra' => ->(f) { f.datos&.factura_fecha&.strftime('%d/%m/%Y') },
    'Centro de operación' => ->(f) { f.datos&.centro_operacion_nombre },
    'Compañía' => ->(f) { f.datos&.centro_operacion_compania },
    'Número de orden' => ->(f) { f.ticket.pqrs_numero_orden },
    'Producto' => ->(f) { f.item ? f.item.producto_nombre : f.producto&.dig('nombre') },
    'Referencia' => ->(f) { f.item ? f.item.producto_referencia : f.producto&.dig('referencia') },
    'Detalle tipificado' => ->(f) { f.item&.detalle_tipificado&.nombre || f.datos&.detalle_tipificado&.nombre },
    'Garantía' => ->(f) { f.garantia&.numero_radicado },
    'Estado garantía' => ->(f) { f.estado(f.garantia) },
    'Motivo de garantía' => ->(f) { f.item_garantia&.motivo_garantia&.nombre },
    'Proceso de garantía' => ->(f) { f.item_garantia&.proceso&.nombre },
    'Decisión' => ->(f) { f.item_garantia&.decision },
    'Apertura garantía' => ->(f) { f.fecha_hora(f.garantia&.abierta_at) },
    'Cierre garantía' => ->(f) { f.fecha_hora(f.garantia&.cerrada_at) },
    'Días hábiles de presupuesto' => ->(f) { f.garantia&.presupuesto_dias_habiles },
    'Observación de cierre' => ->(f) { f.garantia&.observacion_cierre },
    'Devolución' => ->(f) { f.devolucion&.numero_radicado },
    'Estado devolución' => ->(f) { f.estado(f.devolucion) },
    'Motivo de devolución' => ->(f) { f.item_devolucion&.motivo_devolucion&.nombre },
    'Proceso de devolución' => ->(f) { f.item_devolucion&.proceso&.nombre },
    'Consecutivo CRM anterior' => ->(f) { f.metadata['consecutivo_anterior'] },
    'Último proceso CRM anterior' => ->(f) { f.metadata['ultimo_proceso_anterior'] },
    'Registrado en Helic3' => ->(f) { f.fecha_hora(f.ticket.created_at) }
  }.freeze

  # Con solo digitos, Excel los vuelve numero (pierde ceros a la izquierda y pasa a
  # notacion cientifica); un telefono con '+' o '-' al inicio, CSVSafe lo marca con
  # un apostrofo que Excel muestra. Si el valor es un numero de ese tipo (digitos,
  # '+', espacios, guiones, parentesis) se escribe como texto.
  COLUMNAS_TEXTO = ['Identificación', 'Teléfono', 'Número de factura', 'Número de orden'].freeze
  NUMERO_COMO_TEXTO = /\A\+?[\d\s()-]+\z/

  PRECARGA = [
    :categoria, :tipo, :motivo_pqr, :etapa, :resultado, :assignee,
    { datos: :detalle_tipificado },
    { conversation: %i[inbox contact] },
    { garantia: { items: %i[motivo_garantia detalle_tipificado proceso] } },
    { devolucion: { items: %i[motivo_devolucion detalle_tipificado proceso] } }
  ].freeze

  BOM = "\xEF\xBB\xBF".freeze

  # Una fila del archivo: el expediente y, si la fila sale de un producto, el item
  # de garantia o devolucion (item) o el producto de la ficha (producto).
  Fila = Struct.new(:ticket, :item, :producto) do
    def datos = ticket.datos
    def garantia = ticket.garantia
    def devolucion = ticket.devolucion
    def contacto = ticket.conversation&.contact
    def metadata = ticket.pqrs_metadata || {}
    def item_garantia = (item if item.is_a?(Helic3::GarantiaItem))
    def item_devolucion = (item if item.is_a?(Helic3::DevolucionItem))

    def origen
      return 'Migración' if metadata['migrado']
      return 'Agente IA' if metadata['origen'] == 'agente'

      ticket.conversation_id ? 'Conversación' : 'Manual'
    end

    # La misma regla que la columna Vencimiento de la bandeja (relojPill).
    def estado_del_plazo
      return 'Respondida dentro del plazo' if ticket.respondida_at
      return 'Congelado' if ticket.reloj_detenido?

      vence = ticket.plazo_respuesta_vence_at
      return nil unless vence
      return 'Vencido' if vence < Time.current

      "Vence #{en_bogota(vence).strftime('%d/%m')}"
    end

    def estado(registro)
      return nil unless registro

      registro.cerrada_at ? 'Finalizada' : 'En proceso'
    end

    def fecha_hora(momento)
      momento && en_bogota(momento).strftime('%d/%m/%Y %H:%M')
    end

    def fecha(momento)
      momento && en_bogota(momento).strftime('%d/%m/%Y')
    end

    def en_bogota(momento)
      momento.in_time_zone(Helic3::CalendarioHabil::ZONA)
    end
  end

  def initialize(expedientes)
    @expedientes = expedientes.includes(PRECARGA)
  end

  def csv
    lineas = [linea(COLUMNAS.keys.index_with { |encabezado| encabezado })]
    @expedientes.each do |ticket|
      filas_de(ticket).each { |fila| lineas << linea(COLUMNAS.transform_values { |valor| valor.call(fila) }) }
    end
    "#{BOM}#{lineas.join("\n")}\n"
  end

  private

  def filas_de(ticket)
    items = items_de(ticket)
    return items.map { |item| Fila.new(ticket, item, nil) } if items.any?

    productos = productos_de(ticket.datos)
    return [Fila.new(ticket, nil, nil)] if productos.empty?

    productos.map { |producto| Fila.new(ticket, nil, producto) }
  end

  def items_de(ticket)
    items = ticket.garantia&.items.presence || ticket.devolucion&.items || []
    items.sort_by(&:id)
  end

  # Los productos de la ficha (ERP-15); las fichas anteriores guardan uno solo en
  # columnas propias.
  def productos_de(datos)
    return [] unless datos
    return datos.productos if datos.productos.present?
    return [] if datos.producto_nombre.blank?

    [{ 'nombre' => datos.producto_nombre, 'referencia' => datos.producto_referencia }]
  end

  # Una celda por vez para poder dejar como texto las COLUMNAS_TEXTO (="123" es
  # la forma que Excel respeta). Solo se arma la formula con NUMERO_COMO_TEXTO
  # (no admite comillas, asi que no puede salir del literal); todo lo demas pasa
  # por CSVSafe, que neutraliza la inyeccion de formulas.
  def linea(valores)
    valores.map do |columna, valor|
      if COLUMNAS_TEXTO.include?(columna) && valor.to_s.match?(NUMERO_COMO_TEXTO)
        %("=""#{valor}""")
      else
        CSVSafe.generate_line([valor], col_sep: ';').chomp
      end
    end.join(';')
  end
end
