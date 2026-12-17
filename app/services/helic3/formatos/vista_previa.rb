# frozen_string_literal: true

# FMT-02: llena el .fodt de la plantilla (con datos de ejemplo o de un item real) y lo
# convierte a PDF o a Word segun `formato`. Es la MISMA funcion que usa FMT-04 para
# generar: lo que se ve en la vista previa es lo que se guarda.
class Helic3::Formatos::VistaPrevia
  SALIDAS = {
    pdf: { mime: 'application/pdf', ext: 'pdf' },
    docx: { mime: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', ext: 'docx' }
  }.freeze

  # FMT-08: dos elementos de ejemplo para la previa del admin (sin item), que muestran
  # como un set se repite fila por fila; «original / nuevo» en cada uno.
  FILAS_DE_EJEMPLO = [
    { 'PRODUCTO' => 'Silla Milano', 'PRODUCTO_DESCRIPCION' => 'Tela gris', 'PRODUCTO_NUEVO' => 'Silla Turín' },
    { 'PRODUCTO' => 'Mesa Milano', 'PRODUCTO_DESCRIPCION' => 'Madera clara', 'PRODUCTO_NUEVO' => 'Mesa Turín' }
  ].freeze

  def self.call(plantilla:, item: nil, user: nil, formato: :pdf, productos: Helic3::Formatos::Productos.new([]))
    salida = SALIDAS.fetch(formato.to_sym) { raise ArgumentError, "formato no soportado: #{formato}" }
    valores, filas = valores_y_filas(item, user, productos)
    lleno = Helic3::Formatos::LlenarPlantilla.call(plantilla.fodt.download, valores, filas)
    { bytes: convertir(lleno, formato.to_sym), tipo_mime: salida[:mime], extension: salida[:ext] }
  end

  # productos (FMT-08): los elementos que el operador escribio en el modal; se mezclan
  # sobre los datos reales del item y el motor los repite fila por fila. En la previa
  # del admin (sin item) se muestran los datos y dos elementos de ejemplo.
  def self.valores_y_filas(item, user, productos)
    if item
      [Helic3::Formatos::DatosDelFormato.call(item: item, user: user, productos: productos), productos.filas]
    else
      ejemplo = Helic3::Formatos::Productos.new(FILAS_DE_EJEMPLO)
      [Helic3::Formatos::DatosDelFormato::DATOS_DE_EJEMPLO.merge(ejemplo.unidos), ejemplo.filas]
    end
  end

  def self.convertir(fodt, formato)
    if formato == :docx
      Helic3::Formatos::Conversor.a_docx(fodt, extension: 'fodt')
    else
      Helic3::Formatos::Conversor.a_pdf(fodt, extension: 'fodt')
    end
  end
end
