# IND-24: "Productos" de Garantias como el Dash CX -- ranking sin los productos
# sin nombre real, cuantos quedaron sin producto, las opciones del selector y el
# detalle de un producto (sus garantias una por una).
#
# Un producto "sin nombre real" es el que la migracion marco con el texto de los
# que no traian producto; ese texto es el parametro producto_sin_registro
# (sembrado), nunca un literal en el codigo.
class Helic3::Indicadores::ProductosGarantias
  TOP = 20
  PARAMETRO_SIN_REGISTRO = 'producto_sin_registro'.freeze

  COLUMNAS_DETALLE = {
    id: 'helic3_garantia_items.id',
    abierta_at: 'helic3_garantias.abierta_at',
    motivo: 'helic3_catalogo_motivos_garantia.nombre',
    detalle: 'helic3_catalogo_detalles_tipificados.nombre',
    cerrada_at: 'helic3_garantias.cerrada_at',
    display_id: 'helic3_garantias.display_id',
    ticket_id: 'helic3_garantias.ticket_id'
  }.transform_values { |columna| Arel.sql(columna) }.freeze

  def initialize(account:, items:, fecha_local_sql:)
    @account = account
    @items = items
    @fecha_local_sql = fecha_local_sql
  end

  def ranking
    con_nombre.group(:producto_nombre).count
              .map { |nombre, cantidad| { etiqueta: nombre, cantidad: cantidad } }
              .sort_by { |fila| [-fila[:cantidad], fila[:etiqueta]] }
              .first(TOP)
  end

  def sin_producto
    items.count - con_nombre.count
  end

  def disponibles
    con_nombre.distinct.order(:producto_nombre).pluck(:producto_nombre)
  end

  # Cada producto en garantia: fecha de radicacion, motivo, detalle, etapa y caso.
  # La etapa es la de la garantia (Solucionada / En gestion), igual que el filtro.
  def detalle(nombre)
    items.where(producto_nombre: nombre)
         .joins(:garantia).left_joins(:motivo_garantia, :detalle_tipificado)
         .order(Arel.sql("#{fecha_local_sql} DESC"), 'helic3_garantia_items.id')
         .pluck(*COLUMNAS_DETALLE.values)
         .map { |valores| fila_detalle(COLUMNAS_DETALLE.keys.zip(valores).to_h) }
  end

  private

  attr_reader :account, :items, :fecha_local_sql

  def fila_detalle(fila)
    { id: fila[:id], fecha: fila[:abierta_at].in_time_zone(Helic3::CalendarioHabil::ZONA).to_date,
      motivo: fila[:motivo], detalle: fila[:detalle], etapa: fila[:cerrada_at] ? 'solucionada' : 'en_gestion',
      numero_radicado: "#{prefijo_radicado}#{fila[:display_id]}", ticket_id: fila[:ticket_id] }
  end

  # Mismo numero que Helic3::Garantia#numero_radicado, con el prefijo leido una vez.
  def prefijo_radicado
    return @prefijo_radicado if defined?(@prefijo_radicado)

    @prefijo_radicado = Helic3::Catalogo::Parametro.find_by(account: account, clave: Helic3::Garantia::PARAM_PREFIJO)&.valor
  end

  # producto_nombre es obligatorio en el item: el unico "sin nombre real" es el de la migracion.
  def con_nombre
    sin_registro ? items.where.not(producto_nombre: sin_registro) : items
  end

  def sin_registro
    return @sin_registro if defined?(@sin_registro)

    @sin_registro = Helic3::Catalogo::Parametro.find_by(account: account, clave: PARAMETRO_SIN_REGISTRO)&.valor
  end
end
