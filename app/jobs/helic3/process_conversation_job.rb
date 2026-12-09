# frozen_string_literal: true

# Runs the Only Home multi-agent system for an incoming customer message and posts the agent's
# reply back into the Chatwoot conversation. Triggered by the incoming-message webhook; the run
# context is tied to the Chatwoot conversation (display_id) so tools act on the right conversation.
#
# El cerebro del agente es OpenAI con la llave de Super Admin (CFG-01, ver
# Helic3::Agents::LlmRuntime).
#
# El job es grande porque es el punto donde confluyen tres frentes: el flujo E4
# (runner por cuenta + compuertas de intervención y límites), la recolección
# determinista de datos (H3A-17) y la lectura OCR de imágenes (AGT-08). Un
# seguimiento puede extraer las compuertas a objetos; por ahora se agrupa aquí.
# rubocop:disable Metrics/ClassLength
class Helic3::ProcessConversationJob < ApplicationJob
  queue_as :default

  # Mensaje de respaldo cuando el cerebro del agente falla (cuota, timeout, error del proveedor),
  # para no dejar al cliente en silencio.
  FALLBACK_REPLY = 'Estoy teniendo un inconveniente técnico en este momento 🙏. ' \
                   'Por favor intenta de nuevo en unos minutos.'
  # Mensaje al cliente cuando se derivó a un humano pero el agente no dejó texto propio.
  HANDOFF_REPLY = 'Con gusto te comunico con un asesor de Only Home 💙. En un momento te atienden por aquí.'
  # El free tier del LLM limita por minuto (p. ej. "retry in 2s"); reintentamos con una espera corta
  # antes de rendirnos, para que ese límite pasajero sea transparente para el cliente.
  MAX_LLM_ATTEMPTS = 2
  MAX_RETRY_WAIT = 4
  # Mensaje de entrada al runner cuando el cliente solo mandó una foto: el runner
  # necesita un string no vacío, y así el agente sabe que llegó una imagen aunque
  # no haya texto que responder.
  SOLO_IMAGEN_CONTENT = 'El cliente envió una imagen sin texto.'
  # Cuando la foto SÍ trae texto legible (factura/cédula), el mensaje de entrada no debe decir
  # "sin texto": esa contradicción (mensaje dice "sin texto" mientras el contexto trae el texto)
  # hace que el modelo se bloquee y no presente los datos. El texto leído viaja aparte, en el
  # "Contexto de la conversación" que inyecta PqrsAgent.
  IMAGEN_CON_TEXTO_CONTENT = 'El cliente adjuntó una imagen; su texto leído está en el contexto de la conversación.'
  # B3 (revision de Jhan, 23-sep): una nota de voz, un PDF, un video o una
  # ubicacion sin texto tambien deben tener respaldo -- sin esto, mensaje
  # queda en "" y el runner se invoca con una cadena vacia. Las notas de voz
  # son muy frecuentes en WhatsApp.
  SOLO_ADJUNTO_CONTENT = 'El cliente envió un adjunto (audio, documento o video) sin texto.'

  # H3A-17 (determinista): datos del titular que una garantía necesita para la visita/recolección.
  # Si faltan en la ficha, el SISTEMA los pide una sola vez (no depende del LLM). El agente los
  # GUARDA con registrar_datos_cliente cuando el cliente responde.
  DATOS_CLIENTE_REQUERIDOS = %i[cedula direccion ciudad].freeze
  ATRIBUTO_DATOS_SOLICITADOS = 'helic3_datos_solicitados'
  CATEGORIA_GARANTIA = 'garantia'
  MENSAJE_PEDIR_DATOS = 'Para completar tu garantía necesito unos datos del titular: tu número de ' \
                        'cédula, tu dirección y tu ciudad. ¿Me los confirmas, por favor? 💙'

  # Cruce E4 + evidencias/OCR: se conserva el flujo de E4 (runner por cuenta, compuertas de
  # intervención y límites) y se le suman las imágenes/OCR (AGT-08), que se leen en #atender.
  def perform(account_id:, conversation_id:, content:, imagenes: [], hay_adjuntos: imagenes.present?)
    Helic3::Agents::LlmRuntime.configure_agents!
    @account_id = account_id
    @account = Account.find_by(id: account_id)
    @client = Helic3::ChatwootClient.new(account_id: account_id)
    @inbox = inbox_de(conversation_id)
    @runner_service = Helic3::Agents::RunnerService.new(
      account: @account, inbox: @inbox, **Helic3::Agents::LlmRuntime.agents_options
    )
    # H3A-12 (crit 2): el modo (bd | clases) queda en el log de cada ejecucion.
    Rails.logger.info("[Helic3] conv=#{conversation_id} runner_modo=#{@runner_service.modo}")
    # H3A-08 (crit 3): sin agentes activos para la bandeja, se deja al humano.
    return dejar_al_humano(conversation_id) unless @runner_service.hay_agentes?
    # H3A-15 crit 2 / B4: si la conversacion ya no esta en territorio del bot (un humano
    # intervino -> 'open'), la IA no responde. Se mira el ESTADO, no una bandera que nunca
    # se limpia: asi, si el caso se resuelve y el cliente reabre (vuelve a 'pending'), responde.
    return dejar_por_intervencion(conversation_id) unless en_territorio_del_bot?(conversation_id)

    # H3A-11: limites del agente activo (horario / max_respuestas) antes de responder.
    decision = evaluar_limites(conversation_id)
    return aplicar_limite(conversation_id, decision) unless decision.accion == :responder

    atender(conversation_id, content, imagenes: imagenes, hay_adjuntos: hay_adjuntos)
  ensure
    stop_typing(@client, conversation_id) if @client
  end

  private

  # H3A-11: evalua los limites del agente activo (el que retomo el hilo, o el triage
  # en el primer mensaje) contra el numero de respuestas previas de la IA (turn_count).
  def evaluar_limites(conversation_id)
    contexto = Helic3::Agents::ConversationMemory.new(account_id: @account_id, conversation_id: conversation_id).load
    @agente_limites = agente_activo(contexto[:current_agent])
    Helic3::Agents::LimitesService.new(
      agente: @agente_limites, inbox: @inbox, respuestas_previas: contexto[:turn_count]
    ).evaluar
  end

  # agente que retoma el hilo (por codigo) o, si es el primer mensaje, el de sistema (triage).
  def agente_activo(codigo)
    return nil if @inbox.nil?

    agentes = Helic3::Agente.activos_para(@inbox)
    (codigo.present? && agentes.find_by(codigo: codigo)) || agentes.find_by(es_sistema: true)
  end

  # H3A-11 crit 1/2/3: aplica el corte y registra el motivo.
  def aplicar_limite(conversation_id, decision)
    Rails.logger.info("[Helic3][limites] conv=#{conversation_id} #{decision.accion}: #{decision.motivo}")
    return unless decision.accion == :derivar_equipo

    derivar_al_equipo(conversation_id)
  end

  # crit 1: pasa la conversacion al equipo con su mensaje_handoff y team_id. El
  # historial ya vive en Chatwoot, asi que el equipo la retoma con contexto.
  def derivar_al_equipo(conversation_id)
    mensaje = @agente_limites&.mensaje_handoff.presence || HANDOFF_REPLY
    @client.create_message(conversation_id, content: mensaje, message_type: 'outgoing')
    team_id = @agente_limites&.team_id
    @client.assign(conversation_id, team_id: team_id) if team_id.present?
    # B1 (revisión de Jhan): sacar la conversación del territorio del bot, igual que
    # HumanHandoffTool. Sin esto sigue en 'pending', que es lo que atiende el webhook:
    # como el runner no corre, turn_count no cambia y cada mensaje siguiente del cliente
    # volvería a recibir el handoff sin fin. Se hace SIEMPRE, aunque no haya team_id.
    @client.update_status(conversation_id, 'open')
  rescue StandardError => e
    Rails.logger.warn("[Helic3][limites] no se pudo derivar al equipo conv=#{conversation_id}: #{e.message}")
  end

  # corre el multiagente y publica la respuesta. Solo se llega aqui si hay agentes.
  def atender(conversation_id, content, imagenes: [], hay_adjuntos: imagenes.present?)
    memory = Helic3::Agents::ConversationMemory.new(account_id: @account_id, conversation_id: conversation_id)
    # AGT-07: el estado de consentimiento se lee de la conversacion (no de la memoria del
    # modelo), para que el aviso no se repita entre corridas. El triage lo recibe en el state.
    @consentimiento_datos_at = consentimiento_de_datos(conversation_id)
    # B1 (revision #95): el "escribiendo…" va ANTES del OCR. La lectura de imagenes es sincrona y
    # lenta (descarga + tesseract); con 2-3 fotos el cliente veria el chat quieto mas de un minuto
    # si el indicador se prendiera despues. Juan ya lo habia movido; el merge lo revirtio.
    start_typing(@client, conversation_id)
    # AGT-08: el OCR corre SIEMPRE aqui, determinista, no como tool que el modelo deba acordarse
    # de llamar. El texto leido viaja en el state y PqrsAgent lo inyecta en el prompt (camino :bd
    # incluido, ver RunnerService#instrucciones_pqrs).
    @texto_imagenes = Helic3::Agents::LectorDeImagenes.leer(imagenes)
    # Solo cuando hay imagenes: si el OCR de respaldo no esta instalado, PqrsAgent da un mensaje
    # honesto en vez de decir que la foto "no tenia texto legible", que seria falso (AGT-09).
    @ocr_disponible = Helic3::Agents::LectorDeImagenes.disponible? if imagenes.present?

    entrada = { content: content, imagenes: imagenes, hay_adjuntos: hay_adjuntos }
    reply = generate_reply(@client, memory, conversation_id, entrada)
    @client.create_message(conversation_id, content: reply, message_type: 'outgoing') if reply.present?
    emitir_estado(conversation_id)
    encolar_radicacion(conversation_id)
    pedir_datos_cliente_si_faltan(conversation_id)
  end

  # H3A-17 (determinista): en una garantía, si a la ficha le faltan cédula/dirección/ciudad, el
  # SISTEMA los pide una sola vez (marca helic3_datos_solicitados), sin depender de que el agente
  # los pida. El agente solo los GUARDA cuando el cliente responde (registrar_datos_cliente).
  # Best-effort: nunca rompe la corrida.
  def pedir_datos_cliente_si_faltan(display_id)
    # Flujo del mockup: si en ESTE turno llegó una foto con texto legible, el OCR ya trae los
    # datos y el agente los PRESENTA para que el cliente confirme (y los guarda al confirmar,
    # ver PqrsAgent). El pedido determinista duplicaría ese mensaje justo debajo del "¿es
    # correcto?", así que se salta este turno. Sigue de red de seguridad en los turnos SIN foto
    # legible (el cliente solo escribe, o la foto no tenia texto).
    return if @texto_imagenes.present?

    ticket = ticket_garantia_vigente(display_id)
    return if ticket.nil? || datos_cliente_completos?(ticket) || datos_ya_solicitados?(display_id)

    @client.create_message(display_id, content: MENSAJE_PEDIR_DATOS, message_type: 'outgoing')
    @client.update_custom_attributes(display_id, { ATRIBUTO_DATOS_SOLICITADOS => true })
  rescue StandardError => e
    Rails.logger.warn("[Helic3] no se pudieron solicitar los datos del cliente conv=#{display_id}: #{e.message}")
  end

  # expediente de garantía vigente de la conversación (respondida_at: nil, categoría garantía)
  def ticket_garantia_vigente(display_id)
    cid = conversacion(display_id)&.id
    return nil if cid.blank?

    ticket = @account.tickets.where(conversation_id: cid, respondida_at: nil).order(:id).last
    ticket if ticket&.categoria&.codigo == CATEGORIA_GARANTIA
  end

  def datos_cliente_completos?(ticket)
    datos = ticket.datos
    datos.present? && DATOS_CLIENTE_REQUERIDOS.all? { |campo| datos[campo].present? }
  end

  def datos_ya_solicitados?(display_id)
    ActiveModel::Type::Boolean.new.cast(conversacion(display_id)&.custom_attributes&.dig(ATRIBUTO_DATOS_SOLICITADOS))
  end

  def dejar_al_humano(conversation_id)
    Rails.logger.info("[Helic3] sin agentes activos para la bandeja de conv=#{conversation_id}; se deja al equipo humano")
  end

  # H3A-15 crit 2: la conversacion ya no esta en territorio del bot (un humano la tomo).
  def dejar_por_intervencion(conversation_id)
    Rails.logger.info("[Helic3] conv=#{conversation_id} fuera del territorio del bot (intervenida); la IA no responde")
  end

  # H3A-15 crit 2 / B4: territorio del bot = conversacion en 'pending'. Fuera de ahi
  # (open/resolved/snoozed) la atiende una persona y la IA no responde. Se mira el ESTADO
  # y no una bandera que nunca se limpia, para que al reabrirse en 'pending' la IA vuelva.
  # best-effort: ante un error de lectura, se asume territorio del bot (responde).
  def en_territorio_del_bot?(display_id)
    conv = conversacion(display_id)
    # si no se puede resolver la conversacion, best-effort: se asume territorio del bot
    # (responde), igual que antes. Solo se corta cuando SE SABE que ya no esta en 'pending'.
    conv.nil? || conv.status == 'pending'
  rescue StandardError
    true
  end

  # H3A-15 crit 1: publica en la conversacion que agente esta atendiendo. Escribir el
  # custom_attribute dispara conversation.updated (Chatwoot ya lo difunde), asi que la
  # vista en vivo se actualiza sin recargar. Best-effort: nunca rompe la respuesta.
  def emitir_estado(display_id)
    return if @codigo_agente_activo.blank?

    @client.update_custom_attributes(display_id, { helic3_agente_activo: @codigo_agente_activo })
  rescue StandardError => e
    Rails.logger.warn("[Helic3] no se pudo emitir el estado del agente conv=#{display_id}: #{e.message}")
  end

  # N5 (revision de Jhan): la conversacion se resuelve UNA sola vez por corrida y se
  # memoiza; antes se consultaba 2-3 veces (bandeja + consentimiento + cuenta).
  def conversacion(display_id)
    return @conversacion if defined?(@conversacion)

    @conversacion = @account&.conversations&.find_by(display_id: display_id)
  rescue StandardError => e
    Rails.logger.warn("[Helic3] no se pudo resolver la conversación conv=#{display_id}: #{e.message}")
    @conversacion = nil
  end

  # bandeja de la conversacion; el runner filtra los agentes activos por ella (H3A-08)
  def inbox_de(display_id)
    conversacion(display_id)&.inbox
  end

  # AGT-07: lee el sello de consentimiento del atributo de la conversacion (best-effort: si no
  # se puede leer, se asume sin consentimiento y el aviso se mostrara).
  def consentimiento_de_datos(display_id)
    conversacion(display_id)&.custom_attributes&.dig('helic3_consentimiento_datos_at')
  end

  # AGT-06: la radicacion determinista corre en su propio job (async), no aqui, para no
  # retrasar la respuesta ni el indicador de escritura. Se encola SIEMPRE: no se filtra por el
  # agente activo, porque una garantia puede vivir entera en FAQ/cotizacion si el triage no la
  # reenruta (paso no determinista) y entonces nunca se radicaria. El job es idempotente y barato
  # cuando no procede: expediente_existente? (consulta indexada) corta antes de llamar al LLM.
  def encolar_radicacion(display_id)
    Helic3::RadicarAutomaticoJob.perform_later(account_id: @account_id, conversation_id: display_id)
  end

  # Corre el multiagente restaurando el hilo previo. Ante un fallo del LLM devuelve un mensaje de
  # respaldo para que el cliente nunca quede sin respuesta, y no persiste un estado a medias.
  def generate_reply(client, memory, conversation_id, entrada)
    result = run_with_retries(client, memory, conversation_id, entrada)
    # H3A-15: agente que atendio esta corrida (para publicarlo como estado en vivo).
    @codigo_agente_activo = agente_del_resultado(result)

    if result && result.output.to_s.strip.present?
      memory.save(result.context)
      result.output
    elsif escalated?(result)
      HANDOFF_REPLY
    else
      Rails.logger.error("[Helic3] runner sin salida conv=#{conversation_id}: #{result&.error&.message}")
      FALLBACK_REPLY
    end
  rescue StandardError => e
    Rails.logger.error("[Helic3] error procesando conv=#{conversation_id}: #{e.class}: #{e.message}")
    FALLBACK_REPLY
  end

  # H3A-15: codigo del agente que atendio (current_agent del contexto del resultado).
  def agente_del_resultado(result)
    result&.context.is_a?(Hash) ? result.context[:current_agent] : nil
  end

  # ¿El agente derivó la conversación a un humano durante el run? (lo marca HumanHandoffTool).
  def escalated?(result)
    ctx = result&.context
    ctx.respond_to?(:dig) && ctx.dig(:state, :escalated).present?
  end

  # Reintenta ante errores de cuota/tasa (límite por minuto del free tier), reconstruyendo el
  # contexto desde la memoria en cada intento (no se persiste nada hasta que hay una salida válida).
  def run_with_retries(client, memory, conversation_id, entrada)
    result = nil
    mensaje = entrada[:content].presence || mensaje_de_respaldo(entrada)
    MAX_LLM_ATTEMPTS.times do |attempt|
      context = memory.load
      context[:account_id] = @account_id
      context[:state] = { conversation_id: conversation_id, chatwoot_client: client,
                          consentimiento_datos_at: @consentimiento_datos_at, imagenes: entrada[:imagenes],
                          texto_imagenes: @texto_imagenes, ocr_disponible: @ocr_disponible }
      # se conserva el runner de E4 (por cuenta/bandeja: respeta la bandera agentes_desde_bd)
      result = @runner_service.run(mensaje, context: context)
      return result if result.output.to_s.strip.present?

      delay = retry_delay(result.error)
      break if delay.nil? || attempt >= MAX_LLM_ATTEMPTS - 1

      Rails.logger.warn("[Helic3] limite de cuota/tasa del LLM conv=#{conversation_id}; reintento en #{delay}s")
      sleep(delay)
    end
    result
  end

  # B3: sin texto, el respaldo depende de que trajo el mensaje -- una imagen
  # (el OCR ya la leyo, PqrsAgent lo inyecta aparte) o cualquier otro adjunto
  # (audio, documento, video, ubicacion), que el agente no puede leer y debe
  # pedirle al cliente que lo escriba.
  def mensaje_de_respaldo(entrada)
    if entrada[:imagenes].present?
      return @texto_imagenes.present? ? IMAGEN_CON_TEXTO_CONTENT : SOLO_IMAGEN_CONTENT
    end
    return SOLO_ADJUNTO_CONTENT if entrada[:hay_adjuntos]

    entrada[:content]
  end

  # Segundos a esperar si el error es de cuota/tasa (acotado a MAX_RETRY_WAIT), o nil si no procede reintentar.
  def retry_delay(error)
    msg = error&.message.to_s
    return nil unless msg.match?(/quota|rate.?limit|exceeded|429|RESOURCE_EXHAUSTED/i)

    suggested = msg[/retry in ([\d.]+)s/i, 1]&.to_f
    (suggested || 2).clamp(1, MAX_RETRY_WAIT)
  end

  # UX de agente: muestra el indicador de "escribiendo…" mientras se genera la respuesta. Es
  # best-effort: si el indicador falla, no debe impedir que se responda.
  def start_typing(client, conversation_id)
    client.toggle_typing(conversation_id, on: true)
    @typing_on = true
  rescue StandardError => e
    Rails.logger.warn("[Helic3] no se pudo activar el indicador de escritura conv=#{conversation_id}: #{e.message}")
  end

  # N5 (revision de Jhan): solo se apaga si se llego a encender. En el camino sin
  # agentes (dejar_al_humano) nunca hubo start_typing, asi que se evita una llamada
  # de mas a la API por cada conversacion sin agentes.
  def stop_typing(client, conversation_id)
    return unless @typing_on

    client&.toggle_typing(conversation_id, on: false)
    @typing_on = false
  rescue StandardError
    nil
  end
end
# rubocop:enable Metrics/ClassLength
