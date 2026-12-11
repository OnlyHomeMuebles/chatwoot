# frozen_string_literal: true

# CIU-01: catalogo DANE (DIVIPOLA) de departamentos y municipios. Es GLOBAL (sin
# account_id): la division politico-administrativa es la misma para toda cuenta,
# como la llave de OpenAI o la conexion del ERP, y se administra desde Super Admin.
# Reglas (del plan de Jhan, 9-dic-2026):
#  - Los casos referencian el id interno, nunca el codigo DANE: si el DANE cambia
#    un codigo, se edita el registro y ningun caso se rompe.
#  - Un municipio no se borra, se desactiva (por eso :activo, sin borrado fisico).
#  - helic3_municipio_alias guarda las variantes ya resueltas (p. ej. "bogota dc"
#    -> 11001) para que la normalizacion (CIU-03) y la captura (CIU-04) no
#    vuelvan a preguntar por ellas.
class CreateHelic3CatalogoDane < ActiveRecord::Migration[7.2]
  def change
    crear_departamentos
    crear_municipios
    crear_alias
  end

  private

  def crear_departamentos
    create_table :helic3_departamentos do |t|
      t.string  :codigo_dane, null: false, limit: 2
      t.string  :nombre, null: false
      t.boolean :activo, null: false, default: true
      t.timestamps
    end
    add_index :helic3_departamentos, :codigo_dane, unique: true, name: 'idx_h3_departamentos_codigo_dane'
  end

  def crear_municipios
    create_table :helic3_municipios do |t|
      t.references :departamento, null: false,
                                  foreign_key: { to_table: :helic3_departamentos },
                                  index: { name: 'idx_h3_municipios_departamento' }
      t.string  :codigo_dane, null: false, limit: 5
      t.string  :nombre, null: false
      t.boolean :activo, null: false, default: true
      t.timestamps
    end
    add_index :helic3_municipios, :codigo_dane, unique: true, name: 'idx_h3_municipios_codigo_dane'
  end

  def crear_alias
    create_table :helic3_municipio_alias do |t|
      t.references :municipio, null: false,
                               foreign_key: { to_table: :helic3_municipios },
                               index: { name: 'idx_h3_municipio_alias_municipio' }
      t.string :alias_normalizado, null: false
      t.timestamps
    end
    add_index :helic3_municipio_alias, :alias_normalizado, unique: true, name: 'idx_h3_municipio_alias_normalizado'
  end
end
