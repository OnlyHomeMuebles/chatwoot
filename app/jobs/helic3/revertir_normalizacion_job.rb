# frozen_string_literal: true

# CIU-03: revierte una corrida de normalizacion en Sidekiq. El Reversor maneja estados y
# transaccion; si falla, el rollback deja la corrida 'completada' con el error (reintentable).
class Helic3::RevertirNormalizacionJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: false

  def perform(corrida)
    Helic3::Normalizacion::Reversor.revertir(corrida)
  end
end
