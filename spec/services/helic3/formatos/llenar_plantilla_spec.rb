# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Formatos::LlenarPlantilla do
  NS_TEXT = 'urn:oasis:names:tc:opendocument:xmlns:text:1.0'
  NS_TABLE = 'urn:oasis:names:tc:opendocument:xmlns:table:1.0'

  def fodt(cuerpo)
    ns = 'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0"'
    tabla = 'xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0"'
    oficina = 'xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"'
    %(<?xml version="1.0"?><office #{oficina} #{ns} #{tabla}>#{cuerpo}</office>)
  end

  # texto de cada text:p de la salida, en orden de documento.
  def parrafos_de(salida)
    Nokogiri::XML(salida).xpath('//text:p', 'text' => NS_TEXT).map(&:text)
  end

  it 'reemplaza un marcador partido en tres text:span con formatos distintos [CA3]' do
    xml = fodt('<text:p><text:span>Hola {{CLI</text:span><text:span>EN</text:span><text:span>TE}}!</text:span></text:p>')
    salida = described_class.call(xml, 'CLIENTE' => 'Ana')
    expect(Nokogiri::XML(salida).text).to eq('Hola Ana!')
  end

  it 'escapa valores con < > & y deja XML valido [CA4]' do
    xml = fodt('<text:p><text:span>{{CLIENTE}}</text:span></text:p>')
    salida = described_class.call(xml, 'CLIENTE' => '<script> & "x"')
    doc = Nokogiri::XML(salida)
    expect(doc.errors).to be_empty
    expect(doc.text).to eq('<script> & "x"')
  end

  it 'tolera espacios dentro de las llaves' do
    xml = fodt('<text:p><text:span>{{ CLIENTE }}</text:span></text:p>')
    expect(described_class.marcadores_de(xml)).to eq(['CLIENTE'])
    salida = described_class.call(xml, 'CLIENTE' => 'Ana')
    expect(Nokogiri::XML(salida).text).to eq('Ana')
  end

  it 'reduce saltos de linea del valor a espacio' do
    xml = fodt('<text:p><text:span>{{DIRECCION}}</text:span></text:p>')
    salida = described_class.call(xml, 'DIRECCION' => "Calle 1\nApto 2")
    expect(Nokogiri::XML(salida).text).to eq('Calle 1 Apto 2')
  end

  it 'marcadores_de encuentra en parrafos, encabezados y tablas' do
    xml = fodt('<text:h><text:span>{{RADICADO}}</text:span></text:h><text:p><text:span>{{CLIENTE}}</text:span></text:p>')
    expect(described_class.marcadores_de(xml)).to contain_exactly('RADICADO', 'CLIENTE')
  end

  it 'no re-interpreta un marcador que venga dentro de un valor (evita inyeccion)' do
    xml = fodt('<text:p><text:span>{{CLIENTE}}</text:span></text:p>')
    salida = described_class.call(xml, 'CLIENTE' => 'Pedro {{PRODUCTO}}', 'PRODUCTO' => 'Sofa')
    expect(Nokogiri::XML(salida).text).to eq('Pedro {{PRODUCTO}}')
  end

  it 'un valor que es literalmente un marcador no cuelga el proceso' do
    xml = fodt('<text:p><text:span>{{CLIENTE}}</text:span></text:p>')
    salida = described_class.call(xml, 'CLIENTE' => '{{CLIENTE}}')
    expect(Nokogiri::XML(salida).text).to eq('{{CLIENTE}}')
  end

  describe 'FMT-08: varios elementos de un set (filas)' do
    it 'clona un parrafo de solo marcador por cada fila, dentro de su celda y en orden [CA1]' do
      xml = fodt('<table:table><table:table-row><table:table-cell>' \
                 '<text:p><text:span>{{PRODUCTO_NUEVO}}</text:span></text:p>' \
                 '</table:table-cell></table:table-row></table:table>')
      filas = [{ 'PRODUCTO_NUEVO' => 'Silla A' }, { 'PRODUCTO_NUEVO' => 'Mesa B' }, { 'PRODUCTO_NUEVO' => 'Silla C' }]

      salida = described_class.call(xml, { 'PRODUCTO_NUEVO' => 'Silla A, Mesa B, Silla C' }, filas)

      celda = Nokogiri::XML(salida).at_xpath('//table:table-cell', 'table' => NS_TABLE)
      expect(celda.xpath('.//text:p', 'text' => NS_TEXT).map(&:text)).to eq(['Silla A', 'Mesa B', 'Silla C'])
    end

    it 'alinea dos marcadores en parrafos distintos: la fila 2 queda en la posicion 2 de cada uno [CA1]' do
      xml = fodt('<text:p><text:span>{{PRODUCTO}}</text:span></text:p>' \
                 '<text:p><text:span>{{PRODUCTO_NUEVO}}</text:span></text:p>')
      filas = [{ 'PRODUCTO' => 'Mesa', 'PRODUCTO_NUEVO' => 'Mesa Nogal' },
               { 'PRODUCTO' => 'Silla', 'PRODUCTO_NUEVO' => 'Silla Roble' }]

      salida = described_class.call(xml,
                                   { 'PRODUCTO' => 'Mesa, Silla', 'PRODUCTO_NUEVO' => 'Mesa Nogal, Silla Roble' },
                                   filas)

      expect(parrafos_de(salida)).to eq(['Mesa', 'Silla', 'Mesa Nogal', 'Silla Roble'])
    end

    it 'un parrafo con texto propio NO se clona: sale una linea con los valores por coma [CA3]' do
      xml = fodt('<text:p><text:span>PRODUCTO: {{PRODUCTO}}</text:span></text:p>')
      filas = [{ 'PRODUCTO' => 'A' }, { 'PRODUCTO' => 'B' }, { 'PRODUCTO' => 'C' }]

      salida = described_class.call(xml, { 'PRODUCTO' => 'A, B, C' }, filas)

      expect(parrafos_de(salida)).to eq(['PRODUCTO: A, B, C'])
    end

    it 'con una sola fila la salida es identica a llamar sin filas (regresion) [CA2]' do
      xml = fodt('<text:p><text:span>{{PRODUCTO}}</text:span></text:p>')

      sin_filas = described_class.call(xml, 'PRODUCTO' => 'Mesa')
      con_una = described_class.call(xml, { 'PRODUCTO' => 'Mesa' }, [{ 'PRODUCTO' => 'Mesa' }])

      expect(con_una).to eq(sin_filas)
    end

    it 'no re-interpreta un marcador que venga en el valor de una fila (evita inyeccion)' do
      xml = fodt('<text:p><text:span>{{PRODUCTO}}</text:span></text:p>')
      filas = [{ 'PRODUCTO' => 'Mesa' }, { 'PRODUCTO' => '{{CLIENTE}}' }]

      salida = described_class.call(xml,
                                   { 'PRODUCTO' => 'Mesa, {{CLIENTE}}', 'CLIENTE' => 'Ana' },
                                   filas)

      expect(parrafos_de(salida)).to eq(['Mesa', '{{CLIENTE}}'])
    end
  end
end
