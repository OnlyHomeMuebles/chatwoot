# frozen_string_literal: true

# RES-01: la puerta por la que una PQR se resuelve. Registra el resultado y
# deriva las consecuencias de las MARCAS del catalogo (cierra_pqr, abre_garantia,
# aprobacion_humana), nunca de condicionales por codigo. Un servicio, dos
# consumidores: lo llama el panel (humano) y la tool del agente (AGT-03).
# Hermano de Radicar: alli nace el expediente, aqui se resuelve.
class Helic3::Casos::Resolver
  # GAR-10: causa propia (sigue siendo ArgumentError: quien ya la rescataba no cambia).
  class SinDatosGarantia < ArgumentError; end

  # actor: quien resuelve (el User; nulo si es el agente). Se persiste en la
  # bitacora de eventos (EVT-01), no en el ticket.
  # garantia: datos opcionales { cobertura_ciudad:, items: [...] } que solo se
  # usan cuando el resultado abre garantia (GAR-02).
  def initialize(ticket:, resultado:, actor: nil, origen: :humano, garantia: nil)
    @ticket = ticket
    @resultado = resultado
    @actor = actor
    @origen = origen
    @garantia = garantia
  end

  # ¿la PQR ya quedó decidida? Respondida por una persona, o con garantía abierta.
  # Fuente única del candado (#223): la usan los dos caminos de #call y la tool AGT-03
  # (ResolverPqrTool), para no reimplementar el criterio en tres lugares.
  def self.decidido?(ticket)
    ticket.respondida_at.present? || ticket.garantia.present?
  end

  def call
    Helic3::Ticket.transaction do
      # Camino 1: el agente PROPONE algo que exige visto bueno humano. No se
      # aplica nada y el reloj sigue corriendo: legalmente la PQR no se respondio.
      if @resultado.aprobacion_humana? && @origen == :agente
        # Candado (#223): si una persona ya resolvió la PQR (respondida) o ya hay
        # garantía, la decisión está tomada; el agente no vuelve a proponer ni la
        # devuelve a Decisiones.
        return @ticket if self.class.decidido?(@ticket)

        propuesta_previa = @ticket.pqrs_metadata['resultado_propuesto_id']
        guardar_propuesta
        registrar_evento('resultado_propuesto', payload: { 'resultado_id' => @resultado.id }) if propuesta_previa != @resultado.id
        return @ticket
      end

      # Candado humano (#223): simétrico al del agente, sobre el camino que aplica.
      # Una PQR ya respondida (o con garantía) no se re-resuelve desde una cola de
      # Decisiones stale: sobreescribir el resultado dejaría la garantía existente
      # huérfana (p. ej. «No procede» con una garantía viva).
      return @ticket if self.class.decidido?(@ticket)

      # estados previos: para registrar SOLO las transiciones que de verdad
      # ocurren (idempotencia: resolver dos veces no duplica eventos).
      resultado_previo = @ticket.resultado_id
      ya_respondido = @ticket.respondida_at.present?
      tenia_garantia = @ticket.garantia.present?

      # Caminos 2 y 3: se aplica de verdad. Si venia una propuesta guardada, se
      # limpia (ya se resuelve en serio).
      limpiar_propuesta
      @ticket.resultado = @resultado
      @ticket.responder! if @resultado.cierra_pqr?
      garantia = abrir_garantia if @resultado.abre_garantia?
      @ticket.save!

      registrar_transiciones(resultado_previo, ya_respondido, tenia_garantia, garantia)
      @ticket
    end
  end

  private

  # una entrada de bitacora por cada transicion real (EVT-01). El origen y el
  # actor son los de esta resolucion.
  def registrar_evento(tipo, garantia: nil, payload: {})
    Helic3::Evento.registrar!(ticket: @ticket, tipo: tipo, origen: @origen,
                              actor: @actor, garantia: garantia, payload: payload)
  end

  def registrar_transiciones(resultado_previo, ya_respondido, tenia_garantia, garantia)
    registrar_evento('resultado_aplicado', payload: { 'resultado_id' => @resultado.id }) if @ticket.resultado_id != resultado_previo
    registrar_evento('respondida') if !ya_respondido && @ticket.respondida_at.present?
    registrar_garantia_abierta(garantia) if garantia && !tenia_garantia
  end

  # COR-06: procesos_iniciales fija con que proceso nacio cada producto, para
  # que el correo de apertura no dependa de movimientos posteriores.
  def registrar_garantia_abierta(garantia)
    iniciales = garantia.items.order(:id).map { |item| { 'item_id' => item.id, 'proceso_id' => item.proceso_id } }
    registrar_evento('garantia_abierta', garantia: garantia,
                                         payload: { 'garantia_id' => garantia.id, 'procesos_iniciales' => iniciales })
  end

  # la propuesta del agente vive en pqrs_metadata (una nota al margen), NO en el
  # campo oficial resultado_id: una intencion no es un hecho consumado.
  def guardar_propuesta
    @ticket.pqrs_metadata = @ticket.pqrs_metadata.merge(
      'resultado_propuesto_id' => @resultado.id,
      'propuesto_at' => Time.current.iso8601,
      'propuesto_por' => 'agente'
    )
    @ticket.save!
  end

  # al aplicar de verdad, la propuesta pendiente ya no tiene sentido: se borra.
  def limpiar_propuesta
    @ticket.pqrs_metadata = @ticket.pqrs_metadata.except(
      'resultado_propuesto_id', 'propuesto_at', 'propuesto_por'
    )
  end

  # GAR-02: cuando el resultado abre garantia, se crea el radicado. Un resultado
  # que abre garantia SIN datos (ciudad + productos) es un 422: no se puede abrir
  # un radicado vacio. La contradiccion motivo 'nunca' la valida AbrirGarantia.
  def abrir_garantia
    raise SinDatosGarantia, 'un resultado que abre garantía requiere ciudad y productos' if @garantia.blank?

    Helic3::Casos::AbrirGarantia.new(
      ticket: @ticket,
      cobertura_ciudad: @garantia[:cobertura_ciudad],
      items: @garantia[:items] || []
    ).call
  end
end
