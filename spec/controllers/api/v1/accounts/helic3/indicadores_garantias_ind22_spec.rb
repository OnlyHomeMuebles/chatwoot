# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Indicadores de Garantias (IND-22)', type: :request do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/indicadores/garantias" }

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: Time.zone.local(2025, 6, 1, 12, 0))
    Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: Time.zone.local(2026, 3, 1, 12, 0),
                             cerrada_at: Time.zone.local(2026, 3, 5, 12, 0))
  end

  it 'sin anio, aplica el año en curso en hora de Bogota' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['kpis']['garantias']).to eq(1)
    expect(response.parsed_body['anios_disponibles']).to eq([2026, 2025])
  end

  it 'con anio, muestra ese año' do
    get url, params: { anio: 2025 }, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['kpis']['garantias']).to eq(1)
    expect(response.parsed_body['mensual'].pluck('periodo')).to eq(['2025-06'])
  end

  it 'rechaza un estado desconocido con 422' do
    get url, params: { estado: 'cerrada' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'el CSV mensual trae las 7 columnas de la tabla' do
    get "#{url}/csv", params: { seccion: 'mensual' }, headers: agent.create_new_auth_token

    filas = CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';')
    expect(filas.first).to eq(%w[Mes Garantías Facturas Ratio Solucionadas Gestión Subtotal])
    expect(filas.second).to eq(%w[Marzo 1 0 0,0 1 0 0,0])
  end

  it 'el CSV trimestral trae las 7 columnas de la tabla' do
    get "#{url}/csv", params: { seccion: 'trimestral' }, headers: agent.create_new_auth_token

    filas = CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';')
    expect(filas.first).to eq(%w[Trimestre Garantías Facturas Ratio Solucionadas Gestión Subtotal])
    expect(filas.second.first).to eq('T1 (Ene–Mar)')
  end
end
