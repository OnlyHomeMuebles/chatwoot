json.array! @formatos do |formato|
  json.id formato.id
  json.codigo formato.codigo
  json.nombre formato.nombre
  json.activo formato.activo
  # FMT-09: lo que la pantalla necesita para ofrecer (o no) eliminarlo y que avisar.
  json.de_fabrica formato.de_fabrica?
  json.documentos_generados formato.documentos_generados
  json.procesos_sugeridos formato.procesos_sugeridos.order(:posicion).pluck(:nombre)
  json.activa_id formato.plantillas.activa.first&.id
  json.versiones formato.plantillas.order(version: :desc) do |plantilla|
    json.id plantilla.id
    json.version plantilla.version
    json.estado plantilla.estado
    json.marcadores plantilla.marcadores
    # FMT-13: quien la subio, cuando y cuantos documentos genero (por que sigue guardada).
    json.subido_por plantilla.subido_por_nombre
    json.subida_at plantilla.created_at
    json.documentos plantilla.documentos_generados
  end
end
