# frozen_string_literal: true

# IND-27: siembra las equivalencias de tiendas (patron SIE-01: el seeder solo
# CREA lo que falta, no pisa ediciones).
class SiembraAliasCentrosOperacion < ActiveRecord::Migration[7.2]
  def up
    Account.find_each { |cuenta| Helic3::Catalogo::SeederService.new(cuenta).sembrar! }
  end

  def down
    say 'IND-27 no revierte la siembra de alias de tiendas.'
  end
end
