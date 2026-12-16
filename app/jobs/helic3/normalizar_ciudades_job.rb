# frozen_string_literal: true

# CIU-03: aplica la normalizacion de ciudades en Sidekiq para no bloquear la pantalla. El
# Aplicador maneja estados y transaccion; si falla deja la corrida 'fallida' y relanza.
class Helic3::NormalizarCiudadesJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: false

  def perform(corrida, decisiones)
    Helic3::Normalizacion::Aplicador.aplicar(corrida, decisiones)
  end
end
