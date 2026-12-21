# frozen_string_literal: true

# FMT-02: catalogo de los formatos de garantia de Karen (visita tecnica, recoleccion,
# etc.). Un formato tiene muchas versiones de plantilla (helic3_plantillas_formato);
# solo una queda activa. Comparte columnas y validaciones con los demas catalogos via
# Helic3::Catalogo::Comun (cuenta, codigo, nombre, posicion, activo).
class Helic3::Catalogo::Formato < ApplicationRecord
  # inflector latino: sin esto Rails buscaria "helic3_catalogo_formatoes".
  self.table_name = 'helic3_catalogo_formatos'

  include Helic3::Catalogo::Comun

  # FMT-09: va ANTES de los has_many; si no, dependent: :destroy borraria las versiones
  # antes de revisar las reglas.
  before_destroy :solo_se_elimina_sin_uso

  # al eliminar el formato se van sus versiones y, con ellas, sus archivos.
  # La FK formato_id la infiere Rails del nombre de esta clase.
  has_many :plantillas, class_name: 'Helic3::PlantillaFormato',
                        inverse_of: :formato, dependent: :destroy
  # los procesos que lo sugieren al generar quedan sin sugerencia (igual que la FK).
  has_many :procesos_sugeridos, class_name: 'Helic3::Catalogo::ProcesoGarantia', foreign_key: :formato_sugerido_id,
                                inverse_of: :formato_sugerido, dependent: :nullify

  # los siembra SeederService: si se borraran, la siguiente siembra los recrearia.
  def de_fabrica?
    Helic3::Catalogo::SeederService::FORMATOS.pluck(:codigo).include?(codigo)
  end

  # el documento no tiene FK al formato, solo codigo_formato en su metadata (Generar).
  def documentos_generados
    Helic3::Documento.where(account_id: account_id, clase: 'formato')
                     .where("metadata->>'codigo_formato' = ?", codigo).count
  end

  # por que no se puede eliminar, o nil si se puede.
  def motivo_no_eliminable
    return I18n.t('helic3.formatos.sigue_activo') if activo
    return I18n.t('helic3.formatos.de_fabrica') if de_fabrica?

    generados = documentos_generados
    I18n.t('helic3.formatos.con_documentos', count: generados) if generados.positive?
  end

  private

  # Los locks evitan la carrera con reactivar, subir y Generar (que toma la plantilla
  # FOR SHARE antes de guardar): lo que alcanzo a entrar se ve al contar.
  def solo_se_elimina_sin_uso
    lock!
    plantillas.lock.pluck(:id)
    motivo = motivo_no_eliminable
    return if motivo.nil?

    errors.add(:base, motivo)
    throw(:abort)
  end
end
