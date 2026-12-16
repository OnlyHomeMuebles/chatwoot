# frozen_string_literal: true

# CIU-05: liga las coberturas ya sembradas a su municipio del catálogo DANE (patrón
# SIE-01: el seeder solo rellena lo que falta, no pisa ediciones). Corre sembrar! en
# cada cuenta para que las 10 coberturas existentes queden ligadas por municipio_id.
class LigaCoberturasAMunicipio < ActiveRecord::Migration[7.2]
  def up
    Account.find_each { |cuenta| Helic3::Catalogo::SeederService.new(cuenta).sembrar! }
  end

  def down
    say 'CIU-05 no revierte la liga de coberturas a su municipio.'
  end
end
