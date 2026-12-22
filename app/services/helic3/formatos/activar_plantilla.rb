# frozen_string_literal: true

# FMT-11: activa una version de plantilla y limpia las demas del formato. Antes
# (FMT-02) la activa anterior solo pasaba a retirada y las versiones se acumulaban
# (fila + 2 archivos en S3 cada una). Ahora, al activar (con la nueva ya revisada en
# la vista previa, nunca al subir):
#   - las retiradas que nunca generaron un documento se eliminan con sus archivos;
#   - las que si generaron quedan retiradas: son la constancia ante la SIC.
# Los borradores no se tocan (volver a una retirada no descarta un borrador pendiente).
# Todo va en una transaccion: Active Storage borra los archivos de S3 en
# after_destroy_commit, asi que si algo falla no se pierde ningun archivo.
class Helic3::Formatos::ActivarPlantilla
  def self.call(plantilla:, user:)
    new(plantilla, user).call
  end

  def initialize(plantilla, user)
    @plantilla = plantilla
    @user = user
  end

  def call
    Helic3::PlantillaFormato.transaction do
      # update_all a proposito: retiro en bloque la activa anterior (cambio de estado
      # directo, sin callbacks) antes de activar esta; asi nunca hay dos activas.
      otras.activa.update_all(estado: 'retirada') # rubocop:disable Rails/SkipsModelValidations
      @plantilla.update!(estado: 'activa', activada_at: Time.current, activada_por_id: @user.id)
      otras.where(estado: 'retirada').sin_documentos.find_each { |candidata| eliminar_si_sigue_sin_uso(candidata) }
    end
    @plantilla
  end

  private

  # carrera con Generar: entre la consulta y el borrado otra peticion pudo generarle un
  # documento. Se bloquea la fila (Generar la toma FOR SHARE antes de guardar) y se
  # vuelve a contar; si ya tiene documentos, se queda retirada.
  def eliminar_si_sigue_sin_uso(candidata)
    candidata.lock!
    candidata.destroy! if candidata.documentos_generados.zero?
  end

  def otras
    @plantilla.formato.plantillas.where.not(id: @plantilla.id)
  end
end
