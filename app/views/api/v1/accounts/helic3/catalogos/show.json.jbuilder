json.tipos @tipos do |tipo|
  json.call(tipo, :id, :codigo, :nombre, :plazo_dias_habiles, :derecho_peticion)
end

json.motivos_pqr @motivos_pqr do |motivo|
  json.call(motivo, :id, :codigo, :nombre, :abre_garantia, :plazo_dias_habiles)
  json.categoria do
    json.call(motivo.categoria, :id, :codigo, :nombre)
  end
end

json.etapas_pqr @etapas_pqr do |etapa|
  json.call(etapa, :id, :codigo, :nombre, :detiene_reloj, :visible_cliente, :inicial)
end

json.resultados @resultados do |resultado|
  json.call(resultado, :id, :codigo, :nombre, :cierra_pqr, :abre_garantia, :aprobacion_humana, :requiere_admin)
end

# GAR-05: las tres listas del formulario de apertura de garantia. La ciudad
# decide la cobertura (y con ella el proceso inicial); motivo y detalle
# clasifican cada producto.
# GAR-06: proceso_inicial_nombre es el proceso con el que arranca la garantia en esa ciudad
# (origen_ruta es su codigo). El modal lo muestra como ayuda; el nombre sale del catalogo.
procesos_por_codigo = @procesos_garantia.index_by(&:codigo)
json.coberturas_ciudad @coberturas_ciudad do |ciudad|
  # CIU-05: municipio_id para que el modal precargue la cobertura cruzando id
  # contra id con el municipio de la ficha (antes se comparaba por nombre).
  json.call(ciudad, :id, :codigo, :nombre, :tecnico_propio, :municipio_id)
  json.proceso_inicial_nombre procesos_por_codigo[ciudad.origen_ruta]&.nombre
end

json.motivos_garantia @motivos_garantia do |motivo|
  json.call(motivo, :id, :codigo, :nombre)
end

json.detalles_tipificados @detalles_tipificados do |detalle|
  json.call(detalle, :id, :codigo, :nombre)
end

# IND-01: etapa del producto de garantia, para el filtro de la seccion Indicadores.
json.procesos_garantia @procesos_garantia do |proceso|
  json.call(proceso, :id, :codigo, :nombre)
end

# ERP-08: si el modulo ERP esta encendido (ERP-04). El wizard muestra el boton
# "Consultar Siesa" solo cuando esto es true.
json.erp_habilitado Helic3::Erp.habilitado?

# IND-06: motivo propio de Devolucion, para el filtro de esa pestaña de
# Indicadores (detalle/proceso reusan los catalogos de garantia de arriba).
json.motivos_devolucion @motivos_devolucion do |motivo|
  json.call(motivo, :id, :codigo, :nombre)
end
