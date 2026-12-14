# IND-27: nombre alterno de una tienda -> nombre de la tienda en las facturas
# ("Desc. C.O."). Lo usa la carga de devoluciones para cruzarlas con la
# facturacion; se siembra por migracion (Helic3::Catalogo::SeederService).
# == Schema Information
#
# Table name: helic3_centro_operacion_alias
#
#  id             :bigint           not null, primary key
#  nombre         :string           not null
#  nombre_alterno :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  account_id     :bigint           not null
#
# Indexes
#
#  idx_h3_co_alias_account_nombre  (account_id,nombre_alterno) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#
class Helic3::CentroOperacionAlias < ApplicationRecord
  self.table_name = 'helic3_centro_operacion_alias'

  belongs_to :account

  validates :nombre_alterno, :nombre, presence: true
  validates :nombre_alterno, uniqueness: { scope: :account_id }

  # { clave normalizada del alias => nombre de la tienda en facturas }
  def self.mapa(account)
    where(account: account).to_h do |fila|
      [Helic3::Indicadores::CentrosGarantias.clave_de(fila.nombre_alterno), fila.nombre]
    end
  end
end
