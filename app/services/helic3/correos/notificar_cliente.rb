# frozen_string_literal: true

# COR-06 (T4): decide que correo informativo recibe el cliente por un evento de
# la bitacora y deja constancia de si salio o por que no. Lo llama
# Helic3::NotificarClienteJob, que encola el propio evento al confirmarse.
#
# | evento              | plantilla                        | condicion                              |
# | respondida          | cierre_caso                      | el caso no tiene garantia              |
# | etapa_cambiada      | cierre_caso                      | etapa final y el caso no tiene garantia |
# | garantia_abierta    | la del primer proceso, una por   | payload procesos_iniciales (Resolver)  |
# |                     | proceso inicial distinto         |                                        |
# | proceso_avanzado    | la del proceso nuevo             |                                        |
# | garantia_finalizada | cierre_caso                      | ninguno en garantia negada             |
#
# Sin plantilla activa no sale nada ni se registra. Con correos_cliente_activos
# apagado no sale nada (correos_desactivados); si existe correo_destino_pruebas
# todo va a esa direccion y la bitacora guarda destinatario_original.
class Helic3::Correos::NotificarCliente
  MOTIVOS = %w[sin_correo smtp_error bandeja_no_configurada correos_desactivados garantia_negada].freeze
  PROCESO_NEGADA = 'garantia_negada'

  def self.call(evento:)
    new(evento: evento).call
  end

  def initialize(evento:)
    @evento = evento
    @ticket = evento.ticket
    @account = evento.account
  end

  def call
    envios.each { |plantilla, item| notificar(plantilla, item) }
  end

  private

  attr_reader :evento, :ticket, :account

  # [plantilla, item] por cada correo que produce el evento (item nil en los de
  # cierre: sus datos salen del expediente).
  def envios
    case evento.tipo
    when 'respondida', 'etapa_cambiada' then pqr_finalizada_sin_garantia? ? envio_de_cierre : []
    when 'garantia_abierta' then envios_de_apertura
    when 'proceso_avanzado' then envio_de_proceso(evento.payload['item_id'], evento.payload['proceso_id'])
    when 'garantia_finalizada' then envio_de_cierre
    else []
    end
  end

  def envio_de_cierre
    plantilla = plantillas.find_by(disparador: 'cierre_caso')
    plantilla ? [[plantilla, nil]] : []
  end

  # un correo por proceso inicial distinto, con los datos del primer producto en ese proceso.
  def envios_de_apertura
    Array(evento.payload['procesos_iniciales']).uniq { |inicial| inicial['proceso_id'] }
                                               .flat_map { |inicial| envio_de_proceso(inicial['item_id'], inicial['proceso_id']) }
  end

  def envio_de_proceso(item_id, proceso_id)
    plantilla = plantillas.find_by(disparador: 'proceso_garantia', proceso_garantia_id: proceso_id)
    item = Helic3::GarantiaItem.find_by(id: item_id) if plantilla
    item ? [[plantilla, item]] : []
  end

  def plantillas
    Helic3::PlantillaCorreo.activas.where(account: account)
  end

  # con garantia, para el cliente el caso sigue: su cierre lo avisa garantia_finalizada.
  def pqr_finalizada_sin_garantia?
    return false if ticket.garantia

    evento.tipo == 'respondida' ||
      Helic3::Catalogo::EtapaPqr.find_by(account: account, id: evento.payload['etapa_id'])&.detiene_reloj? == true
  end

  def notificar(plantilla, item)
    return if ya_enviado?(plantilla)

    destinatario = destino_pruebas || ticket.correo_cliente
    motivo = motivo_no_enviado(destinatario)
    return registrar_no_enviado(motivo, plantilla) if motivo

    enviar(plantilla, item, destinatario)
  end

  # por que este correo no puede salir, o nil si puede. La bandeja se valida al
  # enviar (BandejaEnvio.canal! levanta NoConfigurada).
  def motivo_no_enviado(destinatario)
    return 'garantia_negada' if evento.tipo == 'garantia_finalizada' && alguno_negado?
    return 'correos_desactivados' unless correos_activos?

    'sin_correo' if destinatario.nil?
  end

  # cubre los reintentos de Sidekiq: un correo_no_enviado SI puede repetirse
  # (un reintento tras smtp_error que esta vez si sale), pero un correo_enviado
  # nunca se duplica para el mismo evento y plantilla. "Finalizamos tu PQR" sale
  # una sola vez por caso, venga del evento que venga.
  def ya_enviado?(plantilla)
    enviados = Helic3::Evento.where(ticket: ticket, tipo: 'correo_enviado')
                             .where("payload->>'plantilla_id' = ?", plantilla.id.to_s)
    enviados = enviados.where("payload->>'evento_origen_id' = ?", evento.id.to_s) unless plantilla.disparador == 'cierre_caso'
    enviados.exists?
  end

  def alguno_negado?
    ticket.garantia.items.joins(:proceso).exists?(helic3_catalogo_procesos_garantia: { codigo: PROCESO_NEGADA })
  end

  # sin el parametro (o en false) no sale nada: el modulo nace apagado.
  def correos_activos?
    parametro('correos_cliente_activos')&.valor_booleano == true
  end

  def destino_pruebas
    parametro('correo_destino_pruebas')&.valor&.strip.presence
  end

  def parametro(clave)
    Helic3::Catalogo::Parametro.find_by(account: account, clave: clave)
  end

  def datos_para(item)
    return Helic3::Formatos::DatosDelFormato.del_expediente(ticket: ticket, user: evento.actor) if item.nil?

    Helic3::Formatos::DatosDelFormato.call(item: item, user: evento.actor)
  end

  def enviar(plantilla, item, destinatario)
    datos = datos_para(item)
    Helic3::NotificacionesMailer.with(account: account)
                                .correo_proceso(destinatario: destinatario,
                                                asunto: Helic3::Correos::Renderizar.asunto(plantilla.asunto, datos),
                                                cuerpo_html: Helic3::Correos::Renderizar.cuerpo_html(plantilla.cuerpo, datos))
                                .deliver_now
    registrar_enviado(plantilla, destinatario)
  rescue Helic3::Correos::BandejaEnvio::NoConfigurada => e
    Rails.logger.error("[Helic3][correo] evento=#{evento.id}: bandeja no configurada: #{e.message}")
    registrar_no_enviado('bandeja_no_configurada', plantilla)
  rescue *Helic3::Correos::BandejaEnvio::ERRORES_SMTP => e
    Rails.logger.error("[Helic3][correo] evento=#{evento.id}: #{e.class}: #{e.message}")
    registrar_no_enviado('smtp_error', plantilla)
  end

  def registrar_no_enviado(motivo, plantilla)
    registrar('correo_no_enviado', motivo: motivo, plantilla_id: plantilla.id)
  end

  def registrar_enviado(plantilla, destinatario)
    payload = { plantilla_id: plantilla.id, destinatario: destinatario }
    payload[:destinatario_original] = ticket.correo_cliente if destino_pruebas
    registrar('correo_enviado', **payload)
  end

  def registrar(tipo, **payload)
    Helic3::Evento.registrar!(ticket: ticket, tipo: tipo, origen: evento.origen, garantia: evento.garantia,
                              payload: payload.merge(evento_origen_id: evento.id))
  end
end
