# frozen_string_literal: true

# BAN-05: estado del plazo legal de respuesta de la PQR, en SQL, para filtrar la
# bandeja.
#
# Sin responder: vencida (el plazo ya pasó), vence pronto (vence a más tardar el
# día que queda a umbral_amarillo_pqr días hábiles de hoy) o en plazo (después).
# Respondidas: dentro o fuera del plazo según el sello de respuesta.
#
# El corte de "vence pronto" se calcula una vez con Helic3::CalendarioHabil
# (festivos incluidos). Si la cuenta no tiene sembrado el umbral, "vence pronto"
# no está disponible y "en plazo" es todo lo que aún no vence.
class Helic3::Bandeja::Plazo
  ESTADOS = %w[vencida vence_pronto en_plazo respondida_en_plazo respondida_fuera_plazo].freeze
  CLAVE_UMBRAL = Helic3::ParametrosGarantia::CLAVES[:pqr][:umbral_amarillo]

  def initialize(account)
    @account = account
    @ahora = Time.current
  end

  def disponible?(estado)
    ESTADOS.include?(estado) && (estado != 'vence_pronto' || corte.present?)
  end

  # Expedientes de la cuenta en ese estado, o nil si no está disponible.
  def expedientes(estado)
    send(:"expedientes_#{estado}") if disponible?(estado)
  end

  private

  def tickets
    Helic3::Ticket.where(account_id: @account.id)
  end

  def sin_responder
    tickets.where(respondida_at: nil)
  end

  def expedientes_vencida
    sin_responder.where(plazo_respuesta_vence_at: ...@ahora)
  end

  def expedientes_vence_pronto
    sin_responder.where(plazo_respuesta_vence_at: @ahora...corte)
  end

  def expedientes_en_plazo
    sin_responder.where(plazo_respuesta_vence_at: (corte || @ahora)..)
  end

  def expedientes_respondida_en_plazo
    tickets.where('helic3_tickets.respondida_at <= helic3_tickets.plazo_respuesta_vence_at')
  end

  def expedientes_respondida_fuera_plazo
    tickets.where('helic3_tickets.respondida_at > helic3_tickets.plazo_respuesta_vence_at')
  end

  # Inicio (en Bogotá) del día siguiente al último día que cuenta como "pronto".
  def corte
    return @corte if defined?(@corte)

    umbral = Helic3::Catalogo::Parametro.find_by(account_id: @account.id, clave: CLAVE_UMBRAL)&.valor_entero
    return @corte = nil if umbral.nil?

    ultimo_dia = Helic3::CalendarioHabil.new.sumar_dias_habiles(Helic3::CalendarioHabil.hoy, umbral)
    @corte = (ultimo_dia + 1).in_time_zone(Helic3::CalendarioHabil::ZONA)
  end
end
