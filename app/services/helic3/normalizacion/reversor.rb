# frozen_string_literal: true

# CIU-03: revierte una corrida de normalizacion. Por cada ficha que toco, devuelve ciudad a su
# valor anterior y deja municipio_id en null. Los alias aprendidos NO se borran (la decision ya
# se tomo). Todo en una transaccion: si algo falla, la corrida queda 'fallida'.
module Helic3::Normalizacion::Reversor
  module_function

  # @return [Helic3::Normalizacion::Corrida]
  def revertir(corrida)
    corrida.update!(estado: 'revirtiendo')

    ActiveRecord::Base.transaction do
      corrida.cambios.includes(:ticket_dato).find_each do |cambio|
        cambio.ticket_dato.update!(ciudad: cambio.ciudad_anterior, municipio_id: cambio.municipio_id)
      end
      corrida.update!(estado: 'revertida')
    end

    corrida
  rescue StandardError => e
    corrida.update!(estado: 'fallida', mensaje_error: e.message)
    raise
  end
end
