# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Indicadores::PeriodosGarantias do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:carga) { Helic3::Carga.create!(account: account, tipo: 'facturas', modo: 'anexar', nombre_archivo: 'f.csv') }
  let(:motivo) { Helic3::Catalogo::MotivoGarantia.create!(account: account, nombre: 'Calidad', codigo: 'calidad') }

  def crear_garantia(abierta_at:, cerrada_at: nil, motivo: nil)
    garantia = Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: abierta_at, cerrada_at: cerrada_at)
    Helic3::GarantiaItem.create!(account: account, garantia: garantia, producto_nombre: 'Sofá', motivo_garantia: motivo)
    garantia
  end

  def crear_facturas(cantidad, fecha:, subtotal: 1000)
    cantidad.times do |indice|
      Helic3::FacturaVenta.create!(account: account, carga: carga, numero_documento: "F-#{fecha}-#{indice}",
                                   centro_operacion: 'OM Manizales', fecha: fecha, valor_subtotal: subtotal)
    end
  end

  def indicadores(filtros = {})
    Helic3::Indicadores::Garantias.call(account: account, filtros: { anio: 2026 }.merge(filtros))
  end

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    crear_garantia(abierta_at: Time.zone.local(2026, 1, 10, 12, 0), cerrada_at: Time.zone.local(2026, 1, 20, 12, 0),
                   motivo: motivo)
    crear_garantia(abierta_at: Time.zone.local(2026, 1, 15, 12, 0))
    crear_facturas(40, fecha: Date.new(2026, 1, 5), subtotal: 1500.5)
    crear_facturas(10, fecha: Date.new(2026, 2, 5))
    crear_facturas(3, fecha: Date.new(2025, 1, 5))
  end

  it 'cada mes trae garantias, facturas, ratio, solucionadas, gestion y subtotal' do
    enero = indicadores[:mensual].find { |fila| fila[:periodo] == '2026-01' }

    expect(enero).to eq(periodo: '2026-01', cantidad: 2, facturas: 40, ratio: 5.0, solucionadas: 1, en_proceso: 1,
                        subtotal: 60_020.0)
  end

  it 'un mes con facturas y sin garantias aparece con 0 y ratio 0%' do
    febrero = indicadores[:mensual].find { |fila| fila[:periodo] == '2026-02' }

    expect(febrero).to include(cantidad: 0, facturas: 10, ratio: 0.0)
  end

  it 'el trimestre suma lo mismo que sus meses' do
    expect(indicadores[:trimestral]).to eq(
      [{ periodo: '2026-T1', cantidad: 2, facturas: 50, ratio: 4.0, solucionadas: 1, en_proceso: 1, subtotal: 70_020.0 }]
    )
  end

  it 'el Total del mensual coincide con las tarjetas' do
    resultado = indicadores
    mensual = resultado[:mensual]

    expect(mensual.sum { |fila| fila[:cantidad] }).to eq(resultado[:kpis][:garantias])
    expect(mensual.sum { |fila| fila[:facturas] }).to eq(resultado[:kpis][:facturas])
    expect(mensual.sum { |fila| fila[:subtotal] }).to eq(resultado[:kpis][:subtotal])
  end

  it 'con 2026 elegido no aparece ningun dato de 2025' do
    expect(indicadores[:mensual].pluck(:periodo)).to all(start_with('2026'))
    expect(indicadores[:kpis][:facturas]).to eq(50)
  end

  it 'filtrar por motivo cambia garantias y ratio, pero no las facturas' do
    resultado = indicadores(motivo_garantia_id: motivo.id)

    expect(resultado[:kpis]).to include(garantias: 1, facturas: 50, ratio: 2.0)
  end

  it 'filtra por estado: solucionada o en gestion' do
    expect(indicadores(estado: 'solucionada')[:kpis]).to include(garantias: 1, solucionadas: 1, en_proceso: 0)
    expect(indicadores(estado: 'en_gestion')[:kpis]).to include(garantias: 1, solucionadas: 0, en_proceso: 1)
  end

  it 'anios_disponibles: años con garantias o facturas, mas el año en curso, del mas reciente al mas viejo' do
    expect(indicadores[:anios_disponibles]).to eq([2026, 2025])
  end
end
