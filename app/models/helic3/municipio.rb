# frozen_string_literal: true

# CIU-01: municipio DANE (DIVIPOLA). El codigo_dane son 5 digitos: los 2 primeros
# son el departamento. El nombre se guarda legible (Santiago de Cali), no en las
# mayusculas del archivo del DANE, porque va tal cual en formatos PDF y correos.
# == Schema Information
#
# Table name: helic3_municipios
#
#  id              :bigint           not null, primary key
#  activo          :boolean          default(TRUE), not null
#  codigo_dane     :string(5)        not null
#  nombre          :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  departamento_id :bigint           not null
#
# Indexes
#
#  idx_h3_municipios_codigo_dane   (codigo_dane) UNIQUE
#  idx_h3_municipios_departamento  (departamento_id)
#
# Foreign Keys
#
#  fk_rails_...  (departamento_id => helic3_departamentos.id)
#
class Helic3::Municipio < ApplicationRecord
  self.table_name = 'helic3_municipios'

  belongs_to :departamento, class_name: 'Helic3::Departamento', inverse_of: :municipios
  has_many :alias_municipio, class_name: 'Helic3::MunicipioAlias',
                             dependent: :destroy, inverse_of: :municipio

  validates :codigo_dane, presence: true, uniqueness: true, length: { is: 5 }
  validates :nombre, presence: true

  scope :activos, -> { where(activo: true) }
end
