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
  end
end
