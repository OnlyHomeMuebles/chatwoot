# frozen_string_literal: true

# IND-20: pasa la PRIMERA hoja de un .fods (OpenDocument plano, el XML que
# LibreOffice saca de un .xlsx -- ver Conversor.a_csv) a CSV separado por
# tabulador, listo para Helic3::Cargas::ImportarFacturas.
#
# Por que .fods y no el CSV que LibreOffice exporta directo: ese CSV escribe
# los numeros y las fechas "como se ven" en el idioma del servidor (1,234.5 o
# 1.234,5; 12/10/26 o 10/12/2026), y el importador no puede saber cual le
# llego. En el .fods cada celda trae su valor crudo en un atributo
# (office:value="1234567.89", office:date-value="2026-12-10"), sin importar
# el formato con que se vea en Excel.
#
# Lo que sale va en la convencion que el importador ya lee: decimal con coma y
# sin separador de miles (1234567,89) y fechas ISO (2026-12-10).
#
# Lectura en streaming (Nokogiri::XML::Reader): el archivo real de facturas
# (~35.000 filas) da un XML de decenas de MB que no conviene cargar como DOM.
class Helic3::Formatos::HojaFods
  TIPOS_NUMERICOS = %w[float currency percentage].freeze
  CELDAS = %w[table:table-cell table:covered-table-cell].freeze
  TEXTOS = [Nokogiri::XML::Reader::TYPE_TEXT, Nokogiri::XML::Reader::TYPE_SIGNIFICANT_WHITESPACE].freeze

  def self.a_csv(xml)
    new(xml).a_csv
  end

  def initialize(xml)
    @xml = xml
  end

  def a_csv
    CSV.generate(col_sep: "\t") do |csv|
      filas { |fila| csv << fila }
    end
  end

  private

  attr_reader :xml

  def filas(&)
    hojas = 0
    Nokogiri::XML::Reader(xml).each do |nodo|
      if inicio?(nodo, 'table:table')
        hojas += 1
        break if hojas > 1
      end
      next unless hojas == 1

      leer_nodo(nodo, &)
    end
  end

  def leer_nodo(nodo, &)
    if nodo.node_type == Nokogiri::XML::Reader::TYPE_END_ELEMENT
      cerrar_celda if CELDAS.include?(nodo.name)
      cerrar_fila(&) if nodo.name == 'table:table-row'
    elsif nodo.node_type == Nokogiri::XML::Reader::TYPE_ELEMENT
      leer_elemento(nodo, &)
    elsif @celda && TEXTOS.include?(nodo.node_type)
      @texto << nodo.value
    end
  end

  def leer_elemento(nodo, &)
    case nodo.name
    when 'table:table-row' then abrir_fila(nodo, &)
    when *CELDAS then abrir_celda(nodo)
    when 'text:p' then nuevo_parrafo
    when 'text:s' then @texto << (' ' * (nodo.attribute('text:c') || 1).to_i) if @celda
    end
  end

  def inicio?(nodo, nombre)
    nodo.node_type == Nokogiri::XML::Reader::TYPE_ELEMENT && nodo.name == nombre
  end

  def abrir_fila(nodo, &)
    @fila = []
    @vacias_pendientes = 0
    @repetir_fila = (nodo.attribute('table:number-rows-repeated') || 1).to_i
    cerrar_fila(&) if nodo.empty_element?
  end

  # Una fila sin ningun valor se salta (Excel deja miles de filas vacias
  # "repetidas" al final). Una fila con datos repetida N veces se escribe N veces.
  def cerrar_fila
    @repetir_fila.times { yield @fila } if @fila.any?(&:present?)
    @fila = nil
  end

  def abrir_celda(nodo)
    @celda = { valor: valor_crudo(nodo), repetir: (nodo.attribute('table:number-columns-repeated') || 1).to_i }
    @texto = +''
    @parrafos = 0
    cerrar_celda if nodo.empty_element?
  end

  def nuevo_parrafo
    return unless @celda

    @texto << "\n" if @parrafos.positive?
    @parrafos += 1
  end

  # Las celdas vacias no se agregan de una vez: Excel marca el resto de la fila
  # como "16.384 columnas vacias repetidas". Se cuentan y solo se escriben si
  # despues aparece una celda con valor.
  def cerrar_celda
    valor = @celda[:valor] || @texto
    if valor.blank?
      @vacias_pendientes += @celda[:repetir]
    else
      @fila.concat([nil] * @vacias_pendientes)
      @vacias_pendientes = 0
      @fila.concat([valor] * @celda[:repetir])
    end
    @celda = nil
  end

  def valor_crudo(nodo)
    tipo = nodo.attribute('office:value-type')
    return nodo.attribute('office:value').to_s.tr('.', ',') if TIPOS_NUMERICOS.include?(tipo)
    return nodo.attribute('office:date-value').to_s[0, 10] if tipo == 'date'
    return nodo.attribute('office:boolean-value') if tipo == 'boolean'

    nil
  end
end
