# frozen_string_literal: true

# RES-01 (seguridad): procede_garantia tambien exige aprobacion humana. Abrir una
# garantia implica costo; el agente la PROPONE y una persona la aprueba, igual que
# negar una garantia o aprobar un retracto. Antes de esto el agente podia abrir
# garantias solo (el resultado no llevaba la marca). El seeder ya la siembra para
# cuentas nuevas; esta migracion pone al dia las cuentas que YA tenian el resultado
# creado (Helic3::Catalogo::SeederService solo crea, no pisa lo existente).
# Idempotente: dejar la marca en true no cambia nada al correr de nuevo.
# Supuesto (pendiente Pedro): que motivos podrian abrirse sin revision -> enum
# motivo_pqr.abre_garantia 'siempre'.
class MarcaProcedeGarantiaAprobacionHumanaHelic3 < ActiveRecord::Migration[7.2]
  def up
    Helic3::Catalogo::Resultado.reset_column_information
    Helic3::Catalogo::Resultado.where(codigo: 'procede_garantia').find_each do |resultado|
      resultado.update!(aprobacion_humana: true)
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration,
          'No se sabe que cuentas tenian la marca antes; revertir reabriria el hueco de que el agente abra garantias solo.'
  end
end
