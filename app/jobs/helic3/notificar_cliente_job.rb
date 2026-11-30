# frozen_string_literal: true

# COR-06 (T3): lo encola Helic3::Evento al confirmarse (after_create_commit), asi
# que corre con los datos del caso ya guardados; si la transaccion se revierte,
# el evento no existe y el job nunca se encola.
class Helic3::NotificarClienteJob < ApplicationJob
  queue_as :default

  def perform(evento_id)
    evento = Helic3::Evento.find_by(id: evento_id)
    return if evento.nil? # el evento pudo borrarse (p. ej. al vaciar un caso migrado)

    Helic3::Correos::NotificarCliente.call(evento: evento)
  end
end
