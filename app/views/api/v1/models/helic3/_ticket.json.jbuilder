json.id resource.id
json.display_id resource.display_id
json.ticket_number resource.ticket_number
json.title resource.title
json.description resource.description
json.status resource.status
json.conversation_id resource.conversation_id
# El frontend habla en display_id (lo que Chatwoot expone como "id" de la
# conversacion). Se expone aparte para que la vista compare display con display y
# nunca manipule el id de base de datos. Nulo si el expediente no tiene conversacion.
json.conversation_display_id resource.conversation&.display_id
json.resolved_at resource.resolved_at
json.created_at resource.created_at
json.updated_at resource.updated_at

# Clasificacion (API-02): cada llave como objeto id/codigo/nombre, o nulo cuando
# no esta asignada — un expediente sin clasificar no rompe la vista.
%i[categoria tipo motivo_pqr resultado etapa].each do |llave|
  registro = resource.public_send(llave)
  if registro
    json.set! llave do
      json.call(registro, :id, :codigo, :nombre)
      # GAR-10: el modal de garantia avisa al abrir si el motivo nunca la abre.
      json.abre_garantia registro.abre_garantia if llave == :motivo_pqr
    end
  else
    json.set! llave, nil
  end
end

# Reloj y radicado (API-02 + SEM-01): los sellos son columnas; el numero y el
# congelamiento se derivan barato. Nulos cuando la categoria no genera radicado.
json.numero_radicado resource.numero_radicado
json.radicada_at resource.radicada_at
json.respondida_at resource.respondida_at
json.cerrada_at resource.cerrada_at
json.plazo_respuesta_vence_at resource.plazo_respuesta_vence_at
json.reloj_detenido resource.reloj_detenido?
json.origen resource.pqrs_metadata&.dig('origen')
# Escalamiento (VIS-03): nivel sobre la MISMA PQR (p. ej. derecho de peticion),
# guardado en pqrs_metadata. Nulo mientras no exista; no se inventa un valor.
json.escalamiento resource.pqrs_metadata&.dig('escalamiento')
# MAN-03: propuesta de resolucion pendiente de aprobacion (la dejo el agente). Nula
# mientras no haya ninguna; el detalle la usa para avisar y enlazar a Decisiones, sin
# duplicar la cola. El objeto completo de la propuesta vive en _decision.json.jbuilder.
json.resultado_propuesto_id resource.pqrs_metadata&.dig('resultado_propuesto_id')

# semaforo y dias_habiles_restantes SOLO en la vista detallada (show/create): en
# el listado costarian una lectura de umbrales + calculo de festivos por fila, y
# en una cuenta sin umbrales sembrados harian fallar TODO el indice con 500. El
# panel los lee del expediente puntual, no de la lista.
if local_assigns.fetch(:detallado, true)
  json.dias_habiles_restantes resource.dias_habiles_restantes
  json.semaforo resource.semaforo
  # COR-05: para que el agente vea ANTES de avanzar un proceso si el cliente
  # tiene un correo valido registrado, sin esperar al resultado del job.
  json.correo_cliente resource.correo_cliente

  # Garantia (GAR-02): el radicado que cuelga del expediente, o nulo si no hay.
  # Solo en detallado: su presupuesto calcula dias habiles y festivos.
  if resource.garantia
    json.garantia do
      json.partial! 'api/v1/models/helic3/garantia', formats: [:json], resource: resource.garantia
    end
  else
    json.garantia nil
  end

  # GAR-09: vigencia de la garantía (dentro/fuera del amparo), para el aviso de
  # "Datos del caso". nil si el expediente no es de garantía o falta el parámetro;
  # en ese caso el frontend no pinta aviso. Solo en detallado: consulta el
  # parámetro una vez por expediente, no una vez por fila de la bandeja.
  vigencia = Helic3::VigenciaGarantia.para(resource)
  if vigencia
    json.vigencia_garantia do
      json.estado vigencia[:estado]
      json.fecha_radicacion vigencia[:fecha_radicacion]
      json.factura_fecha vigencia[:factura_fecha]
      json.amparo_meses vigencia[:amparo_meses]
      json.amparo_hasta vigencia[:amparo_hasta]
      json.antiguedad_meses vigencia[:antiguedad_meses]
    end
  else
    json.vigencia_garantia nil
  end

  # Datos del caso con su procedencia (DAT-01): siempre presente; cada campo es
  # {valor, fuente} o null. resource.datos es nil si aun no se recolecto nada.
  json.datos do
    json.partial! 'api/v1/models/helic3/datos', formats: [:json], resource: resource.datos
  end

  # Bitacora de eventos (EVT-01): las transiciones en orden cronologico, para la
  # tarjeta de actividad de VIS-03. Una consulta sobre el expediente puntual.
  json.eventos resource.eventos.cronologicos.includes(:actor) do |evento|
    json.call(evento, :id, :tipo, :origen, :payload, :created_at)
    if evento.actor
      json.actor do
        json.call(evento.actor, :id, :name)
      end
    else
      json.actor nil
    end
  end

  # Seguimiento de las personas (ACT-01). El panel lo mezcla con los eventos por fecha.
  json.actividades resource.actividades.recientes do |actividad|
    json.call(actividad, :id, :titulo, :detalle, :autor_nombre, :created_at)
  end
end

if resource.assignee.present?
  json.assignee do
    json.partial! 'api/v1/models/agent', formats: [:json], resource: resource.assignee
  end
else
  json.assignee nil
end

if resource.creator.present?
  json.creator do
    json.partial! 'api/v1/models/agent', formats: [:json], resource: resource.creator
  end
else
  json.creator nil
end
