# frozen_string_literal: true

# CIU-01: siembra el catalogo DANE desde el CSV oficial de la DIVIPOLA.
# Patron SIE-01: seeder idempotente, seguro de re-correr. Despues de esta
# primera siembra, Super Admin es la unica fuente de verdad (mismo criterio
# que COR-08 con los correos).
class SiembraHelic3CatalogoDane < ActiveRecord::Migration[7.2]
  def up
    Helic3::Departamento.reset_column_information
    Helic3::Municipio.reset_column_information
    Helic3::Municipios::SeederDivipola.sembrar!
  end

  def down
    say 'CIU-01 no revierte la siembra: el catalogo DANE puede tener ediciones de Super Admin.'
  end
end
