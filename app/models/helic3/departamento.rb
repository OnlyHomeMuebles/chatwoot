# frozen_string_literal: true

# CIU-01: departamento DANE (DIVIPOLA). Global, sin account_id.
# == Schema Information
#
# Table name: helic3_departamentos
#
#  id          :bigint           not null, primary key
#  activo      :boolean          default(TRUE), not null
#  codigo_dane :string(2)        not null
#  nombre      :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  idx_h3_departamentos_codigo_dane  (codigo_dane) UNIQUE
#
class Helic3::Departamento < ApplicationRecord
  self.table_name = 'helic3_departamentos'

  has_many :municipios, class_name: 'Helic3::Municipio',
                        dependent: :restrict_with_error, inverse_of: :departamento

  validates :codigo_dane, presence: true, uniqueness: true, length: { is: 2 }
  validates :nombre, presence: true

  scope :activos, -> { where(activo: true) }
end
