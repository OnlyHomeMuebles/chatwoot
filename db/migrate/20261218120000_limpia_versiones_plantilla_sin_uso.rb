# frozen_string_literal: true

# FMT-11: limpia lo que se acumulo antes de que activar limpiara solo. Elimina las
# versiones RETIRADAS que nunca generaron un documento, con sus dos archivos en S3
# (.docx y .fodt). Las que generaron documentos se conservan: son la constancia ante
# la SIC. Activas y borradores no se tocan. Va por el modelo (no SQL) para que Active
# Storage borre los archivos y no queden huerfanos. Idempotente: una segunda corrida
# no encuentra nada. Deja en el log cuantas borra, para el registro del deploy.
class LimpiaVersionesPlantillaSinUso < ActiveRecord::Migration[7.2]
  def up
    sin_uso = Helic3::PlantillaFormato.where(estado: 'retirada').sin_documentos
    say "FMT-11: #{sin_uso.count} versiones retiradas sin documentos se eliminan"
    sin_uso.find_each(&:destroy!)
  end

  def down
    say 'FMT-11 no revierte: las versiones sin uso borradas no se pueden recuperar.'
  end
end
