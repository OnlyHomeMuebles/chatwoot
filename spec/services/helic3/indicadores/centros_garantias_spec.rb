# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Indicadores::CentrosGarantias do
  let(:account) { create(:account) }
  let(:carga) { Helic3::Carga.create!(account: account, tipo: 'facturas', modo: 'anexar', nombre_archivo: 'f.csv') }

  def crear_garantia(tienda, abierta_at:, cerrada_at: nil)
    ticket = create(:ticket, account: account)
    Helic3::TicketDato.create!(account: account, ticket: ticket, centro_operacion_nombre: tienda) if tienda
    Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: abierta_at, cerrada_at: cerrada_at)
  end

  def crear_facturas(cantidad, tienda:, fecha:)
    cantidad.times do |indice|
      Helic3::FacturaVenta.create!(account: account, carga: carga, numero_documento: "#{tienda}-#{fecha}-#{indice}",
                                   centro_operacion: tienda, fecha: fecha, valor_subtotal: 1000)
    end
  end

  def indicadores(filtros = {})
    Helic3::Indicadores::Garantias.call(account: account, filtros: { anio: 2026 }.merge(filtros))
  end

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    # La ficha escribe la tienda con tilde, minusculas y espacios de mas; la factura, como Siesa.
    crear_garantia('om  cali súr ', abierta_at: Time.zone.local(2026, 1, 10, 12, 0))
    crear_garantia('OM CALI SUR', abierta_at: Time.zone.local(2026, 4, 10, 12, 0), cerrada_at: Time.zone.local(2026, 4, 12))
    crear_garantia('OM Armenia AXM', abierta_at: Time.zone.local(2026, 2, 10, 12, 0))
    crear_garantia(nil, abierta_at: Time.zone.local(2026, 2, 11, 12, 0))
    crear_facturas(40, tienda: 'OM CALI SUR', fecha: Date.new(2026, 1, 5))
    crear_facturas(10, tienda: 'OM CALI SUR', fecha: Date.new(2026, 4, 5))
    crear_facturas(5, tienda: 'OM Pereira', fecha: Date.new(2026, 2, 5))
    crear_facturas(7, tienda: 'OM CALI SUR', fecha: Date.new(2025, 1, 5))
  end

  it 'cruza la tienda de la ficha con el Desc. C.O. de las facturas sin tildes, mayusculas ni espacios de mas' do
    cali = indicadores[:por_centro].find { |fila| fila[:valor] == 'om cali sur' }

    expect(cali).to eq(etiqueta: 'OM CALI SUR', valor: 'om cali sur', cantidad: 2, facturas: 50, ratio: 4.0)
  end

  it 'ordena por ratio, incluye tiendas sin facturas (0%) o sin garantias, y deja "Sin tienda" al final' do
    expect(indicadores[:por_centro].map { |fila| fila.values_at(:valor, :cantidad, :facturas, :ratio) }).to eq(
      [['om cali sur', 2, 50, 4.0], ['om armenia axm', 1, 0, 0.0], ['om pereira', 0, 5, 0.0], [nil, 1, 0, 0.0]]
    )
  end

  it 'la tabla de tiendas suma lo mismo que las tarjetas, con "Sin tienda" incluida' do
    resultado = indicadores

    expect(resultado[:por_centro].sum { |fila| fila[:cantidad] }).to eq(resultado[:kpis][:garantias])
    expect(resultado[:por_centro].sum { |fila| fila[:facturas] }).to eq(resultado[:kpis][:facturas])
  end

  it 'centro_por_mes trae tienda x mes con garantias y facturas' do
    cali = indicadores[:centro_por_mes].select { |fila| fila[:centro] == 'om cali sur' }

    expect(cali).to eq([{ centro: 'om cali sur', periodo: '2026-01', cantidad: 1, facturas: 40 },
                        { centro: 'om cali sur', periodo: '2026-04', cantidad: 1, facturas: 10 }])
  end

  it 'filtrar una tienda cambia tarjetas, mensual, trimestral y ratio a la vez' do
    resultado = indicadores(centro_operacion: 'OM Cali Sur')

    expect(resultado[:kpis]).to include(garantias: 2, solucionadas: 1, facturas: 50, ratio: 4.0)
    expect(resultado[:mensual].pluck(:periodo, :cantidad, :facturas)).to eq([['2026-01', 1, 40], ['2026-04', 1, 10]])
    expect(resultado[:trimestral].pluck(:periodo, :ratio)).to eq([['2026-T1', 2.5], ['2026-T2', 10.0]])
    expect(resultado[:por_centro].pluck(:valor)).to eq(['om cali sur'])
  end

  it 'el filtro ofrece las tiendas con datos del año, sin importar los demas filtros' do
    opciones = indicadores(centro_operacion: 'om pereira', estado: 'solucionada')[:centros_disponibles]

    expect(opciones).to eq([{ valor: 'om armenia axm', etiqueta: 'OM Armenia AXM' },
                            { valor: 'om cali sur', etiqueta: 'OM CALI SUR' },
                            { valor: 'om pereira', etiqueta: 'OM Pereira' }])
  end
end
