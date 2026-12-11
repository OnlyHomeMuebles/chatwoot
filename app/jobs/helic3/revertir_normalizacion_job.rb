# frozen_string_literal: true

# CIU-03: revierte una corrida de normalizacion en Sidekiq. El Reversor maneja estados y
# transaccion; si falla deja la corrida 'fallida' y relanza.
class Helic3::RevertirNormalizacionJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: false

  def perform(corrida)
    Helic3::Normalizacion::Reversor.revertir(corrida)
  end
end
