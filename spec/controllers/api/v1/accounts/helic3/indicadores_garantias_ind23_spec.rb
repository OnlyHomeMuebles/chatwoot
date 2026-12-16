# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Indicadores de Garantias por tienda (IND-23)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/indicadores/garantias" }
  let(:carga) { Helic3::Carga.create!(account: account, tipo: 'facturas', modo: 'anexar', nombre_archivo: 'f.csv') }

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    ['OM CALI SUR', nil].each do |tienda|
      ticket = create(:ticket, account: account)
      Helic3::TicketDato.create!(account: account, ticket: ticket, centro_operacion_nombre: tienda) if tienda
      Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: Time.zone.local(2026, 3, 1, 12, 0))
    end
    4.times do |indice|
      Helic3::FacturaVenta.create!(account: account, carga: carga, numero_documento: "F-#{indice}",
                                   centro_operacion: 'OM CALI SUR', fecha: Date.new(2026, 3, 2), valor_subtotal: 1)
    end
  end

  it 'responde por_centro, centro_por_mes y centros_disponibles' do
    get url, headers: agent.create_new_auth_token, as: :json

    cuerpo = response.parsed_body
    expect(cuerpo['por_centro'].pluck('valor', 'cantidad', 'facturas')).to eq([['om cali sur', 1, 4], [nil, 1, 0]])
    expect(cuerpo['centro_por_mes'].pluck('centro', 'periodo')).to contain_exactly([nil, '2026-03'], ['om cali sur', '2026-03'])
    expect(cuerpo['centros_disponibles']).to eq([{ 'valor' => 'om cali sur', 'etiqueta' => 'OM CALI SUR' }])
  end

  it 'filtra por centro_operacion' do
    get url, params: { centro_operacion: 'om cali sur' }, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['kpis']).to include('garantias' => 1, 'facturas' => 4, 'ratio' => 25.0)
  end

  it 'el CSV de tiendas trae las 4 columnas de la tabla, con "Sin tienda"' do
    get "#{url}/csv", params: { seccion: 'por_centro' }, headers: agent.create_new_auth_token

    filas = CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';')
    expect(filas).to eq([%w[Tienda Garantías Facturas Ratio], ['OM CALI SUR', '1', '4', '25,0'], ['Sin tienda', '1', '0', '0,0']])
  end
end
