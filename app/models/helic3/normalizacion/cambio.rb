# frozen_string_literal: true

# CIU-03: una ficha tocada por una corrida de normalizacion. Guarda la ciudad_anterior (texto
# tal como estaba) y el municipio asignado, para poder revertir exacto. El municipio es opcional:
# una decision puede dejar la ficha con un nombre corregido a mano sin municipio del catalogo.
class Helic3::Normalizacion::Cambio < ApplicationRecord
  self.table_name = 'helic3_normalizacion_cambios'

  belongs_to :corrida, class_name: 'Helic3::Normalizacion::Corrida',
                       foreign_key: :normalizacion_id, inverse_of: :cambios
  belongs_to :ticket_dato, class_name: 'Helic3::TicketDato'
  belongs_to :municipio, class_name: 'Helic3::Municipio', optional: true
end
