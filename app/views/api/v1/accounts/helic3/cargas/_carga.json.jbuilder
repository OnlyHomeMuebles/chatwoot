json.call(carga, :id, :tipo, :nombre_archivo, :modo, :estado, :filas_leidas, :filas_insertadas,
          :filas_actualizadas, :filas_omitidas, :errores, :anio, :tiendas_sin_casar, :created_at)
json.usuario carga.usuario&.name
# IND-20: "K duplicadas omitidas" del Dash CX. Las omitidas por fecha o valor
# ilegible quedan en errores con su numero de fila; el resto son duplicadas.
json.filas_duplicadas carga.filas_omitidas - carga.errores.count { |error| error['fila'] }
