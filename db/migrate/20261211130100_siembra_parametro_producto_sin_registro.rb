# frozen_string_literal: true

# IND-24: siembra producto_sin_registro, patron SIE-01: cada PR que agrega filas
# trae su migracion de siembra. El seeder es idempotente (solo CREA lo que falta,
# no pisa ediciones).
class SiembraParametroProductoSinRegistro < ActiveRecord::Migration[7.2]
  def up
    Account.find_each { |cuenta| Helic3::Catalogo::SeederService.new(cuenta).sembrar! }
  end

  def down
    say 'IND-24 no revierte la siembra de producto_sin_registro.'
  end
end
