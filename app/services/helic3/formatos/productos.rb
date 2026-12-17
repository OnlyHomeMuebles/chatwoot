# frozen_string_literal: true

# FMT-08: los elementos (de un set) que el operador arma en el modal. Solo valen
# para el documento: nunca tocan la PQR ni el ítem. Cada fila trae únicamente
# marcadores editables (PRODUCTO, PRODUCTO_DESCRIPCION, PRODUCTO_NUEVO); todo texto.
class Helic3::Formatos::Productos
  MAXIMO = 20
  SEPARADOR = ', '

  attr_reader :filas

  # corta en MAXIMO + 1 para que Generar pueda avisar "excede?" sin cargar de más.
  def initialize(crudos)
    @filas = Array(crudos).first(MAXIMO + 1).map { |fila| normalizar(fila) }
  end

  def vacia?
    @filas.empty?
  end

  def excede?
    @filas.size > MAXIMO
  end

  # para los marcadores que comparten línea con otro texto y para el título del
  # documento: los valores de todas las filas, en orden, separados por coma.
  def unidos
    claves = @filas.flat_map(&:keys).uniq
    claves.index_with { |clave| @filas.map { |fila| fila[clave] }.compact_blank.join(SEPARADOR) }
  end

  # "Producto nuevo (elemento 2)" por cada casilla que la plantilla usa y quedó vacía.
  def vacios(marcadores_usados)
    editables = Helic3::Formatos::Marcadores.editables
    usados = Array(marcadores_usados) & editables.keys
    @filas.each_with_index.flat_map do |fila, indice|
      usados.select { |marcador| fila[marcador].blank? }
            .map { |marcador| "#{editables.dig(marcador, :etiqueta)} (elemento #{indice + 1})" }
    end
  end

  private

  # solo claves de marcadores editables: un valor colado no pisa un dato del expediente.
  def normalizar(fila)
    fila.to_h.transform_keys(&:to_s)
        .select { |clave, _valor| Helic3::Formatos::Marcadores.editable?(clave) }
        .transform_values { |valor| valor.to_s.squish }
  end
end
