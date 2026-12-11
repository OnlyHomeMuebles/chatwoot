# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Indicadores de Derechos de Peticion (IND-26)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:categoria) { Helic3::Catalogo::Categoria.create!(account: account, nombre: 'PQR', codigo: 'pqr') }
  let(:peticion) do
    Helic3::Catalogo::Tipo.create!(account: account, nombre: 'Petición', codigo: 'peticion', derecho_peticion: true)
  end
  let(:queja) { Helic3::Catalogo::Tipo.create!(account: account, nombre: 'Queja', codigo: 'queja') }
  let(:calidad) do
    Helic3::Catalogo::MotivoPqr.create!(account: account, nombre: 'Calidad', codigo: 'calidad', categoria: categoria)
  end
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/indicadores/pqr" }

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    [[peticion, Time.zone.local(2026, 1, 10, 12, 0), true, calidad], [peticion, Time.zone.local(2026, 1, 20, 12, 0), false, nil],
     [peticion, Time.zone.local(2026, 7, 5, 12, 0), true, calidad], [queja, Time.zone.local(2026, 1, 15, 12, 0), true, nil],
     [queja, Time.zone.local(2025, 5, 1, 12, 0), false, nil]].each do |tipo, radicada_at, respondida, motivo|
      Helic3::Ticket.create!(account: account, title: 'Caso', categoria: categoria, tipo: tipo, motivo_pqr: motivo,
                             radicada_at: radicada_at, respondida_at: (radicada_at + 2.days if respondida))
    end
  end

  def csv(seccion)
    get "#{url}/csv", params: { seccion: seccion, tipo_id: peticion.id }, headers: agent.create_new_auth_token
    CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';')
  end

  it 'sin anio muestra el año en curso y trae los años con datos' do
    get url, headers: agent.create_new_auth_token, as: :json

    cuerpo = response.parsed_body
    expect(cuerpo['anios_disponibles']).to eq([2026, 2025])
    expect(cuerpo['kpis']['radicadas']).to eq(4)
  end

  it 'con el tipo de derecho de peticion no cuenta los demas tipos, y cada mes trae su % respondidas' do
    get url, params: { tipo_id: peticion.id }, headers: agent.create_new_auth_token, as: :json

    cuerpo = response.parsed_body
    expect(cuerpo['kpis']).to include('radicadas' => 3, 'respondidas' => 2, 'pct_respondidas' => 66.7)
    expect(cuerpo['mensual'].first).to eq('periodo' => '2026-01', 'cantidad' => 2, 'respondidas' => 1, 'pendientes' => 1,
                                          'pct_respondidas' => 50.0)
  end

  it 'el CSV mensual trae las columnas de la tabla, con % Resp.' do
    expect(csv('mensual')).to eq([['Mes', 'Total', 'Respondidas', 'Pendientes', 'Resp. %'], %w[2026-01 2 1 1 50,0],
                                  %w[2026-07 1 1 0 100,0]])
  end

  it 'el CSV de motivos trae solo los trimestres con datos y la fila Total' do
    expect(csv('motivo_por_trimestre')).to eq([%w[Motivo T1 T3 Total], %w[Calidad 1 1 2], ['Sin motivo', '1', '0', '1'],
                                               %w[Total 2 1 3]])
  end

  it 'el catalogo de tipos dice cuales son derecho de peticion' do
    get "/api/v1/accounts/#{account.id}/helic3/catalogos", headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['tipos'].map { |tipo| tipo.values_at('codigo', 'derecho_peticion') })
      .to contain_exactly(['peticion', true], ['queja', false])
  end
end
