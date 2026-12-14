# frozen_string_literal: true

# IND-26 (decision D2): la pestana "Derechos de Peticion" de Indicadores arranca
# filtrada por los tipos marcados con este flag, no por un nombre en codigo. Se
# siembra marcado el tipo "Peticion"; Karen lo puede cambiar desde el admin de
# catalogos. Idempotente: solo marca los que se llaman 'peticion'.
class AgregaDerechoPeticionATiposHelic3 < ActiveRecord::Migration[7.2]
  def up
    add_column :helic3_catalogo_tipos, :derecho_peticion, :boolean, default: false, null: false
    Helic3::Catalogo::Tipo.reset_column_information
    Helic3::Catalogo::Tipo.where(codigo: 'peticion').find_each { |tipo| tipo.update!(derecho_peticion: true) }
  end

  def down
    remove_column :helic3_catalogo_tipos, :derecho_peticion
  end
end
