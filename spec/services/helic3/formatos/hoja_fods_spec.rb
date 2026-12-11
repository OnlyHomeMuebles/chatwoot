# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Formatos::HojaFods do
  let(:fods) do
    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0"
                       xmlns:table="urn:oasis:names:tc:opendocument:xmlns:table:1.0"
                       xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">
        <office:body><office:spreadsheet>
          <table:table table:name="Facturas">
            <table:table-row>
              <table:table-cell office:value-type="string"><text:p>Nro documento</text:p></table:table-cell>
              <table:table-cell office:value-type="string"><text:p>Desc. C.O.</text:p></table:table-cell>
              <table:table-cell office:value-type="string"><text:p>Fecha</text:p></table:table-cell>
              <table:table-cell office:value-type="string"><text:p>Valor subtotal</text:p></table:table-cell>
              <table:table-cell table:number-columns-repeated="16380"/>
            </table:table-row>
            <table:table-row>
              <table:table-cell office:value-type="string"><text:p>FV-001</text:p></table:table-cell>
              <table:table-cell office:value-type="string"><text:p>OM<text:s text:c="2"/>CALI SUR</text:p></table:table-cell>
              <table:table-cell office:value-type="date" office:date-value="2026-12-10T00:00:00"><text:p>10/12/26</text:p></table:table-cell>
              <table:table-cell office:value-type="float" office:value="1234567.89"><text:p>1.234.567,89</text:p></table:table-cell>
            </table:table-row>
            <table:table-row>
              <table:table-cell office:value-type="float" office:value="2002"><text:p>2002</text:p></table:table-cell>
              <table:table-cell table:number-columns-repeated="2"/>
              <table:table-cell office:value-type="currency" office:value="500000"><text:p>$ 500.000</text:p></table:table-cell>
            </table:table-row>
            <table:table-row table:number-rows-repeated="1048570"><table:table-cell table:number-columns-repeated="16384"/></table:table-row>
          </table:table>
          <table:table table:name="Otra hoja">
            <table:table-row><table:table-cell office:value-type="string"><text:p>no se lee</text:p></table:table-cell></table:table-row>
          </table:table>
        </office:spreadsheet></office:body>
      </office:document>
    XML
  end

  let(:filas) { CSV.parse(described_class.a_csv(fods), col_sep: "\t") }

  it 'lee solo la primera hoja y salta las filas vacias del final' do
    expect(filas.size).to eq(3)
    expect(filas.first).to eq(['Nro documento', 'Desc. C.O.', 'Fecha', 'Valor subtotal'])
  end

  it 'usa el valor crudo de la celda, no el texto con que se ve en Excel' do
    expect(filas.second).to eq(['FV-001', 'OM  CALI SUR', '2026-12-10', '1234567,89'])
  end

  it 'conserva las celdas vacias intermedias y no agrega las del final' do
    expect(filas.third).to eq(['2002', nil, nil, '500000'])
  end

  it 'el resultado lo procesa el importador de facturas tal cual' do
    expect { Helic3::Cargas::ImportarFacturas.verificar_encabezados!(described_class.a_csv(fods)) }.not_to raise_error
  end
end
