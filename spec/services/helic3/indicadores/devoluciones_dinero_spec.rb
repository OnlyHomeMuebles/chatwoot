# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Indicadores::DevolucionesDinero do
  let(:account) { create(:account) }
  let(:usuario) { create(:user, account: account) }
  let(:carga_facturas) do
    Helic3::Carga.create!(account: account, tipo: 'facturas', modo: 'anexar', usuario: usuario, nombre_archivo: 'f.csv',
                          estado: 'completado')
  end
  let(:carga_devoluciones) do
    Helic3::Carga.create!(account: account, tipo: 'devoluciones', modo: 'anexar', usuario: usuario, nombre_archivo: 'd.csv',
                          estado: 'completado', anio: 2026)
  end

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    # La factura escribe la tienda distinto ("Om Cali Sur"): se casa igual.
    [['Om Cali Sur', 1, 1_000_000], ['OM CALI SUR', 2, 500_000], ['OM ARMENIA AXM', 1, 2_000_000],
     ['OM ARMENIA AXM', 1, 1_000_000]].each_with_index do |(centro, mes, valor), indice|
      Helic3::FacturaVenta.create!(account: account, carga: carga_facturas, numero_documento: "FV-#{indice}", centro_operacion: centro,
                                   fecha: Date.new(2026, mes, 10), valor_subtotal: valor)
    end
    [['OM CALI SUR', 1, 10_000, 'Calidad', 12], ['OM CALI SUR', 2, 5000, 'Calidad', 1], ['OM ARMENIA AXM', 1, 20_000, nil, 1],
     [nil, 4, 1000, 'Otro', nil]].each do |tienda, mes, valor, motivo, mes_facturacion|
      Helic3::DevolucionDinero.create!(account: account, carga: carga_devoluciones, anio: 2026, mes_devolucion: mes, valor: valor,
                                       tienda: tienda, motivo: motivo, mes_facturacion: mes_facturacion)
    end
    Helic3::DevolucionDinero.create!(account: account, carga: carga_devoluciones, anio: 2025, mes_devolucion: 1, valor: 99_000,
                                     tienda: 'OM CALI SUR')
  end

  def indicadores(filtros = {})
    described_class.call(account: account, filtros: { anio: 2026 }.merge(filtros))
  end

  it 'tarjetas: total, valor total, promedio y tiendas afectadas del año' do
    expect(indicadores[:kpis]).to eq(devoluciones: 4, valor_total: 36_000.0, promedio: 9000.0, tiendas_afectadas: 2)
    expect(indicadores[:anios_disponibles]).to eq([2026, 2025])
  end

  it 'por mes: la facturación del mes de todas las tiendas y el % devuelto sobre ella' do
    expect(indicadores[:mensual]).to eq(
      [{ periodo: '2026-01', cantidad: 2, valor_facturacion: 4_000_000.0, valor_devuelto: 30_000.0, pct_dev_fact: 0.75,
         promedio: 15_000.0 },
       { periodo: '2026-02', cantidad: 1, valor_facturacion: 500_000.0, valor_devuelto: 5000.0, pct_dev_fact: 1.0, promedio: 5000.0 },
       { periodo: '2026-04', cantidad: 1, valor_facturacion: 0.0, valor_devuelto: 1000.0, pct_dev_fact: nil, promedio: 1000.0 }]
    )
  end

  it 'por tienda: casa la tienda con sus facturas, incluye "Sin tienda" y la participación suma 100' do
    por_tienda = indicadores[:por_tienda]

    expect(por_tienda.map { |fila| fila.values_at(:etiqueta, :valor_facturacion, :valor_devuelto, :pct_dev_fact) })
      .to eq([['OM ARMENIA AXM', 3_000_000.0, 20_000.0, 0.67], ['OM CALI SUR', 1_500_000.0, 15_000.0, 1.0], [nil, nil, 1000.0, nil]])
    expect(por_tienda.sum { |fila| fila[:pct_participacion] }).to be_within(0.02).of(100)
  end

  it 'con el mes de devolución filtrado, la facturación de cada tienda es la de ese mes' do
    expect(indicadores(mes_devolucion: '1')[:por_tienda].map { |fila| fila.values_at(:etiqueta, :valor_facturacion) })
      .to eq([['OM ARMENIA AXM', 3_000_000.0], ['OM CALI SUR', 1_000_000.0]])
  end

  it 'filtra por tienda, motivo y mes de facturación, y la facturación sigue a la tienda filtrada' do
    expect(indicadores(tienda: 'OM CALI SUR')[:mensual].map { |fila| fila.values_at(:periodo, :valor_facturacion) })
      .to eq([['2026-01', 1_000_000.0], ['2026-02', 500_000.0]])
    expect(indicadores(motivo: 'Calidad')[:kpis][:devoluciones]).to eq(2)
    expect(indicadores(mes_facturacion: '12')[:kpis][:valor_total]).to eq(10_000.0)
  end

  it 'resumen y matriz por motivo, con el motivo vacío como su propia fila' do
    datos = indicadores

    expect(datos[:por_motivo].map { |fila| fila.values_at(:etiqueta, :cantidad, :valor_total, :pct_total) })
      .to eq([[nil, 1, 20_000.0, 55.56], ['Calidad', 2, 15_000.0, 41.67], ['Otro', 1, 1000.0, 2.78]])
    expect(datos[:motivo_por_trimestre]).to include({ motivo: 'Calidad', t1: 2, t2: 0, t3: 0, t4: 0, total: 2 },
                                                    { motivo: 'Otro', t1: 0, t2: 1, t3: 0, t4: 0, total: 1 })
    expect(datos[:motivo_por_mes]).to include({ motivo: 'Calidad', periodo: '2026-02', cantidad: 1 })
  end

  it 'los selectores traen solo las tiendas y motivos con devoluciones en el año' do
    expect(indicadores[:opciones]).to eq(tiendas: ['OM ARMENIA AXM', 'OM CALI SUR'], motivos: %w[Calidad Otro])
  end
end
