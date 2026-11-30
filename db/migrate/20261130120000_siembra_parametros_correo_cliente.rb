# frozen_string_literal: true

# COR-06: siembra bandeja_correo (crm@onlyhome.co) y correos_cliente_activos
# (apagado), patron SIE-01: cada PR que agrega filas trae su migracion de
# siembra. El seeder es idempotente (solo CREA lo que falta, no pisa ediciones).
class SiembraParametrosCorreoCliente < ActiveRecord::Migration[7.2]
  def up
    Account.find_each { |cuenta| Helic3::Catalogo::SeederService.new(cuenta).sembrar! }
  end

  def down
    say 'COR-06 no revierte la siembra de bandeja_correo ni de correos_cliente_activos.'
  end
end
