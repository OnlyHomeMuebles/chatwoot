# IND-23: "Centro de operacion" de Garantias como el Dash CX -- por TIENDA
# (antes era por ciudad del catalogo, cruzada con las tiendas por substring).
#
# La tienda de una garantia es la de su ficha (helic3_ticket_datos.centro_operacion_nombre:
# la migracion la lleno desde "Centros de operacion" y los casos nuevos la traen del
# ERP); la de una factura es su "Desc. C.O." (helic3_facturas_venta.centro_operacion).
# Se cruzan por nombre sin tildes, mayusculas ni espacios de mas, con la misma
# normalizacion de la bandeja (BAN-12). Una garantia sin tienda cae en "Sin tienda"
# (clave nil, el frontend traduce la etiqueta).
#
# Una consulta agrupada por tabla y seccion, nunca una por fila.
class Helic3::Indicadores::CentrosGarantias
  CENTRO_GARANTIA = "NULLIF(#{Helic3::Bandeja::Texto.ficha_normalizada('centro_operacion_nombre')}, '')".freeze
  NOMBRE_GARANTIA = "BTRIM(REGEXP_REPLACE(helic3_ticket_datos.centro_operacion_nombre, '\\s+', ' ', 'g'))".freeze
  NOMBRE_FACTURA = "BTRIM(REGEXP_REPLACE(helic3_facturas_venta.centro_operacion, '\\s+', ' ', 'g'))".freeze
  CENTRO_FACTURA = "NULLIF(#{Helic3::Bandeja::Texto.sql_sin_tildes(NOMBRE_FACTURA)}, '')".freeze
  JOIN_FICHA = 'LEFT JOIN helic3_ticket_datos ON helic3_ticket_datos.ticket_id = helic3_garantias.ticket_id'.freeze

  # El valor del filtro llega como el usuario lo eligio (la clave normalizada) o
  # escrito a mano: se normaliza igual que la columna.
  def self.clave_de(texto)
    Helic3::Bandeja::Texto.sin_tildes(texto.to_s.squish)
  end

  # Filtro centro_operacion de la pestaña, sobre garantias (por su ficha) y facturas.
  def self.filtrar_garantias(scope, account, centro)
    return scope if centro.blank?

    fichas = Helic3::TicketDato.where(account_id: account.id)
                               .where("#{Helic3::Bandeja::Texto.ficha_normalizada('centro_operacion_nombre')} = ?", clave_de(centro))
    scope.where(ticket_id: fichas.select(:ticket_id))
  end

  def self.filtrar_facturas(scope, centro)
    centro.blank? ? scope : scope.where("#{CENTRO_FACTURA} = ?", clave_de(centro))
  end

  def initialize(garantias:, facturas:, fecha_garantia_sql:)
    @garantias = garantias.joins(JOIN_FICHA)
    @facturas = facturas
    @fecha_garantia_sql = fecha_garantia_sql
  end

  # Tienda, garantias, facturas y ratio; de mayor a menor ratio, "Sin tienda" al
  # final (si hay garantias o facturas sin tienda). Una tienda con garantias y
  # sin facturas sale con ratio 0%.
  def por_centro
    por_garantia = resumen(garantias, CENTRO_GARANTIA, NOMBRE_GARANTIA)
    por_factura = resumen(facturas, CENTRO_FACTURA, NOMBRE_FACTURA)
    tiendas = (por_garantia.keys | por_factura.keys).compact.map do |clave|
      fila(clave, por_factura.dig(clave, :nombre) || por_garantia.dig(clave, :nombre), por_garantia, por_factura)
    end
    tiendas = tiendas.sort_by { |f| [-f[:ratio], -f[:cantidad], f[:etiqueta]] }
    por_garantia.key?(nil) || por_factura.key?(nil) ? tiendas + [fila(nil, nil, por_garantia, por_factura)] : tiendas
  end

  # Tienda x mes, para desplegar tienda -> trimestre -> mes sin otra consulta.
  def por_mes
    mes_garantia = Arel.sql("DATE_TRUNC('month', #{fecha_garantia_sql})")
    mes_factura = Arel.sql("DATE_TRUNC('month', helic3_facturas_venta.fecha::timestamp)")
    cantidades = garantias.group(Arel.sql(CENTRO_GARANTIA), mes_garantia).count
    conteos_facturas = facturas.group(Arel.sql(CENTRO_FACTURA), mes_factura).count
    claves = (cantidades.keys | conteos_facturas.keys).sort_by { |centro, mes| [centro.to_s, mes] }
    claves.map do |clave|
      { centro: clave.first, periodo: clave.last.strftime('%Y-%m'),
        cantidad: cantidades[clave] || 0, facturas: conteos_facturas[clave] || 0 }
    end
  end

  # Opciones del filtro "Centro de operacion": las tiendas con datos, por nombre.
  def opciones
    (resumen(facturas, CENTRO_FACTURA, NOMBRE_FACTURA).merge(resumen(garantias, CENTRO_GARANTIA, NOMBRE_GARANTIA)) { |_, f, _| f })
      .except(nil)
      .map { |clave, datos| { valor: clave, etiqueta: datos[:nombre] } }
      .sort_by { |opcion| opcion[:etiqueta] }
  end

  private

  attr_reader :garantias, :facturas, :fecha_garantia_sql

  # { clave_normalizada => { cantidad:, nombre: } } -- el nombre que se muestra es
  # el mas usado entre las filas de la misma tienda (mismo criterio que la bandeja).
  def resumen(scope, clave_sql, nombre_sql)
    scope.group(Arel.sql(clave_sql))
         .pluck(Arel.sql(clave_sql), Arel.sql('COUNT(*)'), Arel.sql("MODE() WITHIN GROUP (ORDER BY #{nombre_sql})"))
         .to_h { |clave, cantidad, nombre| [clave, { cantidad: cantidad, nombre: nombre }] }
  end

  def fila(clave, nombre, por_garantia, por_factura)
    cantidad = por_garantia.dig(clave, :cantidad) || 0
    conteo_facturas = por_factura.dig(clave, :cantidad) || 0
    { etiqueta: nombre, valor: clave, cantidad: cantidad, facturas: conteo_facturas,
      ratio: Helic3::Indicadores::PeriodosGarantias.ratio_de(cantidad, conteo_facturas) }
  end
end
