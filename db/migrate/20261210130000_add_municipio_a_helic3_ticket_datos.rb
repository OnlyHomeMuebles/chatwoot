# frozen_string_literal: true

# CIU-03: la ficha del caso gana municipio_id (FK opcional al catalogo DANE). ciudad (texto) se
# conserva; la normalizacion lo llena y reescribe ciudad con el nombre oficial. Tabla nuestra
# (helic3_), asi que no choca con la regla de no tocar tablas de upstream.
class AddMunicipioAHelic3TicketDatos < ActiveRecord::Migration[7.2]
  def change
    add_reference :helic3_ticket_datos, :municipio, null: true,
                                                    foreign_key: { to_table: :helic3_municipios },
                                                    index: { name: 'idx_h3_ticket_datos_municipio' }
  end
end
