# IND-27: una fila del Excel de devoluciones de dinero (ver
# Helic3::Cargas::ImportarDevoluciones). No es el expediente de devolucion
# (Helic3::Devolucion): es el registro que Pedro lleva aparte, con el valor.
# == Schema Information
#
# Table name: helic3_devoluciones_dinero
#
#  id              :bigint           not null, primary key
#  anio            :integer          not null
#  mes_devolucion  :integer          not null
#  mes_facturacion :integer
#  motivo          :string
#  nombre          :string
#  tienda          :string
#  valor           :decimal(14, 2)   not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  carga_id        :bigint           not null
#
# Indexes
#
#  idx_h3_dev_dinero_account_periodo  (account_id,anio,mes_devolucion)
#  idx_h3_dev_dinero_carga            (carga_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (carga_id => helic3_cargas.id)
#
class Helic3::DevolucionDinero < ApplicationRecord
  self.table_name = 'helic3_devoluciones_dinero'

  belongs_to :account
  belongs_to :carga, class_name: 'Helic3::Carga', inverse_of: :devoluciones_dinero

  validates :valor, numericality: true
  validates :anio, presence: true
  validates :mes_devolucion, inclusion: { in: 1..12 }
  validates :mes_facturacion, inclusion: { in: 1..12 }, allow_nil: true
end
