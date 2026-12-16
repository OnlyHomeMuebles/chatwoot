json.departamentos @departamentos do |departamento|
  json.call(departamento, :id, :nombre)
end

json.municipios @municipios do |municipio|
  json.call(municipio, :id, :nombre, :departamento_id)
end
