# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Indicadores de Devoluciones de dinero (IND-28)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/indicadores/devoluciones" }

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    carga_facturas = Helic3::Carga.create!(account: account, tipo: 'facturas', modo: 'anexar', usuario: agent,
                                           nombre_archivo: 'f.csv', estado: 'completado')
    Helic3::FacturaVenta.create!(account: account, carga: carga_facturas, numero_documento: 'FV-1', centro_operacion: 'OM CALI SUR',
                                 fecha: Date.new(2026, 3, 1), valor_subtotal: 1_000_000)
    carga = Helic3::Carga.create!(account: account, tipo: 'devoluciones', modo: 'anexar', usuario: agent,
                                  nombre_archivo: 'd.csv', estado: 'completado', anio: 2026)
    [['OM CALI SUR', 'Calidad', 30_000], [nil, nil, 10_000]].each do |tienda, motivo, valor|
      Helic3::DevolucionDinero.create!(account: account, carga: carga, anio: 2026, mes_devolucion: 3, valor: valor, tienda: tienda,
                                       motivo: motivo)
    end
  end

  def csv(seccion)
    get "#{url}/csv", params: { seccion: seccion }, headers: agent.create_new_auth_token
    CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';')
  end

  it 'sin anio trae el año en curso, con las secciones del tablero del Dash CX' do
    get url, headers: agent.create_new_auth_token, as: :json

    cuerpo = response.parsed_body
    expect(cuerpo.keys).to contain_exactly('anios_disponibles', 'opciones', 'kpis', 'mensual', 'por_tienda', 'por_motivo',
                                           'motivo_por_trimestre', 'motivo_por_mes')
    expect(cuerpo['kpis']).to eq('devoluciones' => 2, 'valor_total' => 40_000.0, 'promedio' => 20_000.0, 'tiendas_afectadas' => 1)
  end

  it 'filtra por tienda' do
    get url, params: { tienda: 'OM CALI SUR' }, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['kpis']['devoluciones']).to eq(1)
  end

  it 'el CSV mensual trae las columnas de la tabla' do
    expect(csv('mensual')).to eq([['Mes', 'Devoluciones', 'Valor facturación', 'Valor devuelto', 'Dev./Fact. %', 'Promedio'],
                                  ['2026-03', '2', '1000000,0', '40000,0', '4,0', '20000,0']])
  end

  it 'el CSV por tienda nombra la fila sin tienda' do
    expect(csv('por_tienda')).to eq([['Tienda', 'Devoluciones', 'Valor facturación', 'Valor devuelto', 'Dev./Fact. %', 'Part. Dev. %'],
                                     ['OM CALI SUR', '1', '1000000,0', '30000,0', '3,0', '75,0'],
                                     ['Sin tienda', '1', nil, '10000,0', nil, '25,0']])
  end

  it 'el CSV por motivo y la matriz de motivos' do
    expect(csv('por_motivo')).to eq([['Motivo', 'Cantidad', 'Valor total', 'Total %'], ['Calidad', '1', '30000,0', '75,0'],
                                     ['Sin motivo', '1', '10000,0', '25,0']])
    expect(csv('motivo_por_trimestre')).to eq([%w[Motivo T1 Total], %w[Calidad 1 1], ['Sin motivo', '1', '1'], %w[Total 2 2]])
  end

  it 'rechaza una sección que la pestaña ya no tiene' do
    get "#{url}/csv", params: { seccion: 'por_ciudad' }, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:unprocessable_entity)
  end
end
