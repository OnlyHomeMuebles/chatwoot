# Lista de casos individuales de Garantias ("Detalle de clientes y casos",
# mockup v12): ordenada por urgencia (vencidas primero, solucionadas al
# final) y paginada. Vive en su propia clase (mismo criterio aplicado a
# Helic3::Indicadores::DevolucionesCasos en el PR #149) para no inflar
# Helic3::Indicadores::Garantias. Solo las 7 de la pagina final pagan el
# costo de numero_radicado/cliente/centro/proceso.
#
# IND-29: la urgencia (presupuesto en dias habiles) solo se calcula para las
# garantias abiertas; las cerradas (cerrada_at, la misma "Solucionadas" de la
# tarjeta) van al final por id sin cargarse en memoria -- con el año completo
# son la gran mayoria. El nombre sale de la ficha (como la bandeja, BAN-12) y
# el centro es la tienda de la ficha (IND-23).
class Helic3::Indicadores::GarantiasCasos
  POR_PAGINA = 7
  RANGO_URGENCIA = { rojo: 0, amarillo: 1, verde: 2, sin_presupuesto: 3, resuelta: 4 }.freeze

  def initialize(account:, garantias_filtradas:)
    @account = account
    @garantias_filtradas = garantias_filtradas
  end

  def listar(pagina: 1)
    en_gestion, resueltas = claves_abiertas.partition { |clave| clave[:rango] < RANGO_URGENCIA[:resuelta] }
    cerradas = garantias_filtradas.where.not(cerrada_at: nil).pluck(:id).map { |id| clave_resuelta(id) }
    ordenadas = en_gestion.sort_by { |clave| [clave[:rango], clave[:garantia_id]] } +
                (resueltas + cerradas).sort_by { |clave| clave[:garantia_id] }
    paginar(ordenadas, pagina)
  end

  private

  attr_reader :account, :garantias_filtradas

  def claves_abiertas
    calendario = Helic3::CalendarioHabil.new
    parametros = Helic3::ParametrosGarantia.desde_catalogo(account, ambito: :garantia)
    garantias_filtradas.abiertas.includes(items: :proceso)
                       .map { |garantia| clave_urgencia(garantia, parametros, calendario) }
  end

  def clave_urgencia(garantia, parametros, calendario)
    resuelta = garantia.resuelta?
    presupuesto = resuelta ? nil : garantia.presupuesto(parametros: parametros, calendario: calendario)
    { garantia_id: garantia.id, resuelta: resuelta, presupuesto: presupuesto,
      rango: rango_urgencia_de_caso(resuelta, presupuesto) }
  end

  def clave_resuelta(garantia_id)
    { garantia_id: garantia_id, resuelta: true, presupuesto: nil, rango: RANGO_URGENCIA[:resuelta] }
  end

  def filas_de_pagina(claves)
    garantias = Helic3::Garantia.where(id: claves.pluck(:garantia_id))
                                .includes(items: :proceso, ticket: [:datos, { conversation: :contact }])
                                .index_by(&:id)
    claves.map { |clave| fila_de_caso(garantias.fetch(clave[:garantia_id]), clave) }
  end

  # "Ver caso" abre el expediente (ticket_id), exista o no conversacion.
  def fila_de_caso(garantia, clave)
    ticket = garantia.ticket
    {
      id: garantia.id,
      ticket_id: ticket.id,
      numero_radicado: garantia.numero_radicado,
      cliente: cliente_de(ticket),
      centro_operacion: ticket.datos&.centro_operacion_nombre.presence,
      proceso: garantia.proceso_visible&.nombre,
      etapa: clave[:resuelta] ? 'solucionada' : 'en_gestion',
      vencimiento: vencimiento_de_caso(clave[:resuelta], clave[:presupuesto])
    }
  end

  # Mismo criterio de la bandeja (_pqr.json.jbuilder): la ficha primero; los
  # casos migrados no tienen conversacion.
  def cliente_de(ticket)
    ticket.datos&.cliente_nombre.presence || ticket.conversation&.contact&.name
  end

  def vencimiento_de_caso(resuelta, presupuesto)
    return { estado: 'solucionada' } if resuelta

    {
      estado: presupuesto.semaforo.to_s,
      saldo_dias_habiles: presupuesto.saldo,
      fecha_etapa_vigente: presupuesto.fecha_etapa_vigente
    }
  end

  def rango_urgencia_de_caso(resuelta, presupuesto)
    return RANGO_URGENCIA[:resuelta] if resuelta

    RANGO_URGENCIA.fetch(presupuesto.semaforo, RANGO_URGENCIA[:sin_presupuesto])
  end

  def paginar(claves, pagina)
    total = claves.size
    paginas = [(total.to_f / POR_PAGINA).ceil, 1].max
    pagina_actual = pagina.to_i.clamp(1, paginas)
    inicio = (pagina_actual - 1) * POR_PAGINA
    pagina_de_claves = claves.slice(inicio, POR_PAGINA) || []
    { casos: filas_de_pagina(pagina_de_claves), pagina: pagina_actual, paginas: paginas, total: total }
  end
end
