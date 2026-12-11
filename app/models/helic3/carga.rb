# IND-03 (parcial): una fila por archivo subido en "Carga de Datos". IND-27:
# facturas y devoluciones (de dinero) tienen parser; garantias/peticiones no
# (decision D4).
# == Schema Information
#
# Table name: helic3_cargas
#
#  id                 :bigint           not null, primary key
#  anio               :integer
#  errores            :jsonb            not null
#  estado             :string           default("procesando"), not null
#  filas_actualizadas :integer          default(0), not null
#  filas_insertadas   :integer          default(0), not null
#  filas_leidas       :integer          default(0), not null
#  filas_omitidas     :integer          default(0), not null
#  modo               :string           not null
#  nombre_archivo     :string           not null
#  tiendas_sin_casar  :jsonb            not null
#  tipo               :string           not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  account_id         :bigint           not null
#  usuario_id         :bigint
#
# Indexes
#
#  idx_h3_cargas_account       (account_id)
#  idx_h3_cargas_account_tipo  (account_id,tipo)
#
# Foreign Keys
#
#  fk_rails_...  (usuario_id => users.id) ON DELETE => nullify
#
class Helic3::Carga < ApplicationRecord
  self.table_name = 'helic3_cargas'

  # IND-27: el servicio que procesa cada tipo (el job y el controlador lo eligen aqui).
  IMPORTADORES = {
    'facturas' => 'Helic3::Cargas::ImportarFacturas',
    'devoluciones' => 'Helic3::Cargas::ImportarDevoluciones'
  }.freeze
  TIPOS = IMPORTADORES.keys.freeze
  MODOS = %w[sobrescribir anexar].freeze
  ESTADOS = %w[procesando completado fallido].freeze

  belongs_to :account
  belongs_to :usuario, class_name: 'User', optional: true
  has_many :facturas, class_name: 'Helic3::FacturaVenta', inverse_of: :carga, dependent: :restrict_with_error
  has_many :devoluciones_dinero, class_name: 'Helic3::DevolucionDinero', inverse_of: :carga, dependent: :restrict_with_error

  # revision de Jhan (PR #140): el archivo se procesa en un job, fuera de la
  # peticion -- necesita sobrevivir mas alla del tempfile del upload, que Rails
  # borra apenas termina la peticion.
  has_one_attached :archivo

  validates :tipo, inclusion: { in: TIPOS }
  validates :modo, inclusion: { in: MODOS }
  validates :estado, inclusion: { in: ESTADOS }
  validates :nombre_archivo, presence: true
  validates :anio, presence: true, if: -> { tipo == 'devoluciones' }

  def self.importador(tipo)
    IMPORTADORES.fetch(tipo).constantize
  end
end
