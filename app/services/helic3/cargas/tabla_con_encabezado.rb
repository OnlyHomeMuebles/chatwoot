# IND-27: un CSV cuyo encabezado no siempre esta en la primera fila (el Excel
# de devoluciones trae titulos arriba). El encabezado es, entre las primeras
# `filas_para_encabezado`, la fila que mas `columnas` requeridas tenga (la
# primera si empatan); las de arriba se saltan. Las columnas se comparan sin
# tildes ni mayusculas.
class Helic3::Cargas::TablaConEncabezado
  def initialize(contenido, columnas:, filas_para_encabezado:)
    @requeridas = columnas
    # el separador se cuenta en esas primeras lineas, no solo en la primera:
    # una fila de titulo no trae separadores.
    muestra = contenido.each_line.first(filas_para_encabezado).join
    @registros = CSV.parse(contenido, col_sep: ["\t", ';', ','].max_by { |separador| muestra.count(separador) })
    @indice = @registros.first(filas_para_encabezado).each_with_index
                        .max_by { |fila, indice| [coincidencias(fila).size, -indice] }&.last || 0
  end

  def encabezado
    @registros[@indice] || []
  end

  def faltantes
    @requeridas - columnas.keys
  end

  # [numero de fila en el archivo, { columna requerida => valor }], sin filas vacias.
  def filas
    @filas ||= @registros.each_with_index.drop(@indice + 1).filter_map do |fila, indice|
      next if fila.all?(&:blank?)

      [indice + 1, columnas.transform_values { |posicion| fila[posicion] }]
    end
  end

  private

  def columnas
    @columnas ||= coincidencias(encabezado)
  end

  def coincidencias(fila)
    fila.each_with_index.with_object({}) do |(celda, posicion), mapa|
      columna = @requeridas.find { |requerida| normalizar(requerida) == normalizar(celda) }
      mapa[columna] ||= posicion if columna
    end
  end

  def normalizar(texto)
    Helic3::Cargas::ImportarFacturas.normalizar_encabezado(texto)
  end
end
