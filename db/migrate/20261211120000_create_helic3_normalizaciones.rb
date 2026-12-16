# frozen_string_literal: true

# CIU-03: una corrida de normalizacion de ciudades (pantalla de Super Admin, estilo MIG-02).
# helic3_normalizaciones guarda la corrida (por cuenta, estado y conteos); cada
# helic3_normalizacion_cambios registra una ficha tocada con su ciudad anterior, para revertir
# exacto. Tablas nuestras (helic3_), no chocan con la regla de no tocar upstream.
class CreateHelic3Normalizaciones < ActiveRecord::Migration[7.2]
  def change
    crear_normalizaciones
    crear_cambios
  end

  def crear_normalizaciones
    create_table :helic3_normalizaciones do |t|
      t.references :account, null: false, foreign_key: true, index: { name: 'idx_h3_normalizaciones_account' }
      t.string :estado, null: false, default: 'aplicando'
      t.jsonb  :conteos, null: false, default: {}
      t.text   :mensaje_error
      t.bigint :creada_por_id
      t.timestamps
    end
    add_foreign_key :helic3_normalizaciones, :users, column: :creada_por_id, on_delete: :nullify
    add_index :helic3_normalizaciones, :creada_por_id, name: 'idx_h3_normalizaciones_creada_por'
  end

  def crear_cambios
    create_table :helic3_normalizacion_cambios do |t|
      t.references :normalizacion, null: false,
                                   foreign_key: { to_table: :helic3_normalizaciones },
                                   index: { name: 'idx_h3_normalizacion_cambios_normalizacion' }
      # on_delete: :cascade para que borrar una ficha (Vaciar/Revertir de MIG-02, que hace
      # ticket.datos.destroy) se lleve sus cambios de normalización en vez de fallar por FK.
      t.references :ticket_dato, null: false,
                                 foreign_key: { to_table: :helic3_ticket_datos, on_delete: :cascade },
                                 index: { name: 'idx_h3_normalizacion_cambios_ticket_dato' }
      t.string :ciudad_anterior
      # El municipio que la ficha tenía ANTES (para revertir exacto), casi siempre nil.
      t.bigint :municipio_anterior_id
      t.timestamps
    end
  end
end
