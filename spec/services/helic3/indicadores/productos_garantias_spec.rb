# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Indicadores::ProductosGarantias do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:calidad) { Helic3::Catalogo::MotivoGarantia.create!(account: account, nombre: 'Calidad', codigo: 'calidad') }
  let(:tela) do
    Helic3::Catalogo::DetalleTipificado.create!(account: account, nombre: 'Tela motosa', codigo: 'tela_motosa',
                                                motivo_garantia: calidad)
  end
  let(:sin_registro) { 'Producto no registrado en la migración' }

  def crear_garantia(abierta_at:, productos:, cerrada_at: nil)
    garantia = Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: abierta_at, cerrada_at: cerrada_at)
    productos.each { |atributos| Helic3::GarantiaItem.create!(account: account, garantia: garantia, **atributos) }
    garantia
  end

  def indicadores(filtros = {})
    Helic3::Indicadores::Garantias.new(account: account, filtros: { anio: 2026 }.merge(filtros))
  end

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'producto_sin_registro', valor: sin_registro,
                                        unidad: 'texto')
    crear_garantia(abierta_at: Time.zone.local(2026, 3, 1, 12, 0), cerrada_at: Time.zone.local(2026, 3, 9, 12, 0),
                   productos: [{ producto_nombre: 'Cama Sion', motivo_garantia: calidad, detalle_tipificado: tela }])
    crear_garantia(abierta_at: Time.zone.local(2026, 5, 2, 12, 0),
                   productos: [{ producto_nombre: 'Cama Sion' }, { producto_nombre: 'Cama Sion King' }])
    crear_garantia(abierta_at: Time.zone.local(2026, 6, 2, 12, 0), productos: [{ producto_nombre: sin_registro }])
    crear_garantia(abierta_at: Time.zone.local(2026, 6, 3, 12, 0), productos: [{ producto_nombre: sin_registro }])
    crear_garantia(abierta_at: Time.zone.local(2025, 6, 3, 12, 0), productos: [{ producto_nombre: 'Silla 2025' }])
  end

  it 'el ranking deja por fuera los productos sin nombre real y el primero es un producto real' do
    expect(indicadores.call[:por_producto]).to eq([{ etiqueta: 'Cama Sion', cantidad: 2 },
                                                   { etiqueta: 'Cama Sion King', cantidad: 1 }])
  end

  it 'cuenta aparte los productos sin nombre real' do
    expect(indicadores.call[:sin_producto]).to eq(2)
  end

  it 'el selector ofrece los productos reales del año, sin importar los demas filtros' do
    expect(indicadores(producto: 'Cama Sion King').call[:productos_disponibles]).to eq(['Cama Sion', 'Cama Sion King'])
  end

  # El producto se elige de un selector: "Cama" ya no trae todas las camas.
  it 'el filtro de producto es exacto' do
    expect(indicadores(producto: 'Cama Sion').call[:kpis][:garantias]).to eq(2)
    expect(indicadores(producto: 'Cama Sion King').call[:kpis][:garantias]).to eq(1)
    expect(indicadores(producto: 'Cama').call[:kpis][:garantias]).to eq(0)
  end

  it 'el detalle trae una fila por producto en garantia, y suman el recuento de la tabla' do
    detalle = indicadores.detalle_producto('Cama Sion')

    expect(detalle.size).to eq(2)
    expect(detalle.map { |fila| fila.except(:id, :ticket_id, :numero_radicado) }).to eq(
      [{ fecha: Date.new(2026, 5, 2), motivo: nil, detalle: nil, etapa: 'en_gestion' },
       { fecha: Date.new(2026, 3, 1), motivo: 'Calidad', detalle: 'Tela motosa', etapa: 'solucionada' }]
    )
    expect(detalle.pluck(:ticket_id)).to all(eq(ticket.id))
  end

  it 'el detalle respeta los filtros de la pestaña' do
    expect(indicadores(estado: 'solucionada').detalle_producto('Cama Sion').size).to eq(1)
  end

  it 'el numero de caso lleva el prefijo configurado, igual que el radicado' do
    Helic3::Catalogo::Parametro.create!(account: account, clave: Helic3::Garantia::PARAM_PREFIJO, valor: 'G-',
                                        unidad: 'texto')
    garantia = Helic3::Garantia.where(account: account).order(:id).first

    expect(indicadores.detalle_producto('Cama Sion').last[:numero_radicado]).to eq(garantia.numero_radicado)
  end
end
