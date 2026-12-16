# frozen_string_literal: true

# CIU-03: una ficha tocada por una corrida de normalizacion. Guarda el estado ANTERIOR
# (ciudad_anterior: el texto tal como estaba; municipio_id: el municipio que tenia antes, casi
# siempre nil en las fichas viejas), para que el Reversor deje la ficha exactamente como estaba.
class Helic3::Normalizacion::Cambio < ApplicationRecord
  self.table_name = 'helic3_normalizacion_cambios'

  belongs_to :corrida, class_name: 'Helic3::Normalizacion::Corrida',
                       foreign_key: :normalizacion_id, inverse_of: :cambios
  belongs_to :ticket_dato, class_name: 'Helic3::TicketDato'
  # El municipio ANTERIOR (para revertir). Opcional: casi siempre nil en fichas sin normalizar.
  belongs_to :municipio, class_name: 'Helic3::Municipio', foreign_key: :municipio_anterior_id,
                         optional: true
end
