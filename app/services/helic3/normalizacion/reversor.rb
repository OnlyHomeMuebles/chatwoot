# frozen_string_literal: true

# CIU-03: revierte una corrida de normalizacion. Por cada ficha que toco, devuelve ciudad y
# municipio_id a su valor anterior. Los alias aprendidos NO se borran (la decision ya se tomo).
# Todo en una transaccion: si algo falla, el rollback deja los datos aun normalizados, asi que la
# corrida vuelve a 'completada' con el error (no 'fallida') para poder reintentar la reversion.
module Helic3::Normalizacion::Reversor
  module_function

  # @return [Helic3::Normalizacion::Corrida]
  def revertir(corrida)
    corrida.update!(estado: 'revirtiendo')

    ActiveRecord::Base.transaction do
      corrida.cambios.includes(:ticket_dato).find_each do |cambio|
        # update_columns (no update!): no mover updated_at, igual que al aplicar (MIG-02).
        cambio.ticket_dato.update_columns(ciudad: cambio.ciudad_anterior,
                                          municipio_id: cambio.municipio_anterior_id)
      end
      corrida.update!(estado: 'revertida')
    end

    corrida
  rescue StandardError => e
    # El rollback dejo los datos como estaban (normalizados): la corrida sigue siendo 'completada',
    # con el error a la vista, y conserva el boton para reintentar la reversion.
    corrida.update!(estado: 'completada', mensaje_error: e.message)
    corrida
  end
end
