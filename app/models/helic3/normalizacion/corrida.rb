# frozen_string_literal: true

# CIU-03: una corrida de normalizacion de ciudades. Guarda el estado y los conteos; cada ficha
# tocada queda en un Cambio para poder revertir exacto. Una sola corrida en curso por cuenta.
class Helic3::Normalizacion::Corrida < ApplicationRecord
  self.table_name = 'helic3_normalizaciones'

  ESTADOS = %w[aplicando completada revirtiendo revertida fallida].freeze
  EN_CURSO = %w[aplicando revirtiendo].freeze

  belongs_to :account
  belongs_to :creada_por, class_name: 'User', optional: true

  has_many :cambios, class_name: 'Helic3::Normalizacion::Cambio', foreign_key: :normalizacion_id,
                     inverse_of: :corrida, dependent: :destroy

  validates :estado, inclusion: { in: ESTADOS }

  scope :en_curso, -> { where(estado: EN_CURSO) }

  def en_curso?
    estado.in?(EN_CURSO)
  end
end
