# frozen_string_literal: true

# IND-27: el Excel de devoluciones de dinero que Pedro carga (antes vivia solo en
# el Dash CX). El archivo no trae llave ni año: el año sale del selector de la
# carga y "Sobrescribir" reemplaza los meses de ese año que trae el archivo.
#
# helic3_centro_operacion_alias: nombre alterno de una tienda -> nombre de la
# tienda en las facturas ("CALI SUR" -> "OM CALI SUR"), para cruzar las
# devoluciones con la facturacion. Se siembra por migracion, no en codigo.
class CreaDevolucionesDineroHelic3 < ActiveRecord::Migration[7.2]
  def change
    crear_devoluciones_dinero
    crear_alias_tiendas
    add_column :helic3_cargas, :anio, :integer
    add_column :helic3_cargas, :tiendas_sin_casar, :jsonb, default: [], null: false
  end

  private

  def crear_devoluciones_dinero
    create_table :helic3_devoluciones_dinero do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.references :carga, null: false, foreign_key: { to_table: :helic3_cargas }, index: { name: 'idx_h3_dev_dinero_carga' }
      t.string :nombre
      t.decimal :valor, precision: 14, scale: 2, null: false
      t.integer :anio, null: false
      t.integer :mes_devolucion, null: false
      t.integer :mes_facturacion
      t.string :tienda
      t.string :motivo
      t.timestamps
    end
    add_index :helic3_devoluciones_dinero, %i[account_id anio mes_devolucion], name: 'idx_h3_dev_dinero_account_periodo'
  end

  def crear_alias_tiendas
    create_table :helic3_centro_operacion_alias do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.string :nombre_alterno, null: false
      t.string :nombre, null: false
      t.timestamps
    end
    add_index :helic3_centro_operacion_alias, %i[account_id nombre_alterno], unique: true, name: 'idx_h3_co_alias_account_nombre'
  end
end
