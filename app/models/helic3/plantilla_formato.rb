# frozen_string_literal: true

# FMT-02: una version de plantilla de un formato. Guarda el .docx original (como lo
# subio Karen) y su conversion a .fodt (lo que se rellena). Estados: borrador ->
# activa -> retirada. Por formato hay varias versiones pero solo una activa (lo
# garantiza el indice parcial de la migracion). FMT-11: una version que genero
# documentos no se borra (es la constancia ante la SIC de con que plantilla se
# imprimio); la activa tampoco. Un borrador o una retirada sin uso, si.
class Helic3::PlantillaFormato < ApplicationRecord
  self.table_name = 'helic3_plantillas_formato'

  ESTADOS = %w[borrador activa retirada].freeze

  belongs_to :account
  belongs_to :formato, class_name: 'Helic3::Catalogo::Formato'
  # subio/activo: se guarda quien, pero si el usuario se borra la FK queda en null
  # (on_delete: :nullify en la migracion) y ademas guardamos el nombre como instantanea.
  belongs_to :subido_por, class_name: 'User', optional: true
  belongs_to :activada_por, class_name: 'User', optional: true

  # Active Storage: el .docx tal cual, y el .fodt (OpenDocument plano) que se llena.
  has_one_attached :original
  has_one_attached :fodt

  validates :estado, inclusion: { in: ESTADOS }
  validates :version, numericality: { only_integer: true, greater_than: 0 }

  scope :activa, -> { where(estado: 'activa') }
  # FMT-11: versiones que nunca generaron un documento. El documento no tiene FK a la
  # plantilla, solo plantilla_id en su metadata (lo guarda Generar desde FMT-04). El
  # IS NOT NULL evita la trampa de NOT IN con un NULL, que devolveria cero filas.
  scope :sin_documentos, lambda {
    where.not(id: documentos_de_formato.where("metadata->>'plantilla_id' IS NOT NULL")
                                       .select(Arel.sql("(metadata->>'plantilla_id')::bigint")))
  }

  before_destroy :solo_se_borra_sin_uso

  def self.documentos_de_formato
    Helic3::Documento.where(clase: 'formato')
  end

  def documentos_generados
    self.class.documentos_de_formato.where("metadata->>'plantilla_id' = ?", id.to_s).count
  end

  private

  # throw(:abort) cancela el destroy (devuelve false). La activa nunca: dejaria al
  # formato sin plantilla para generar; salvo que se elimine el formato entero (FMT-09).
  def solo_se_borra_sin_uso
    if estado == 'activa' && destroyed_by_association.nil?
      errors.add(:base, 'la plantilla activa no se puede borrar')
      throw(:abort)
    end
    usados = documentos_generados
    return if usados.zero?

    errors.add(:base, "la plantilla generó #{usados} #{usados == 1 ? 'documento' : 'documentos'} y se conserva como constancia")
    throw(:abort)
  end
end
