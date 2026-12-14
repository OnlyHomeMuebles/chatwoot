# frozen_string_literal: true

# CIU-01: alias normalizado de un municipio. Guarda variantes ya resueltas
# ("bogota dc" -> Bogota D.C.) para que la normalizacion y la captura reconozcan
# el municipio sin volver a preguntar. El alias se guarda ya normalizado
# (minusculas, sin tildes ni puntuacion); lo normaliza Helic3::Municipios::Resolver.
# == Schema Information
#
# Table name: helic3_municipio_alias
#
#  id                :bigint           not null, primary key
#  alias_normalizado :string           not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  municipio_id      :bigint           not null
#
# Indexes
#
#  idx_h3_municipio_alias_municipio    (municipio_id)
#  idx_h3_municipio_alias_normalizado  (alias_normalizado) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (municipio_id => helic3_municipios.id)
#
class Helic3::MunicipioAlias < ApplicationRecord
  self.table_name = 'helic3_municipio_alias'

  belongs_to :municipio, class_name: 'Helic3::Municipio', inverse_of: :alias_municipio

  validates :alias_normalizado, presence: true, uniqueness: true
end
