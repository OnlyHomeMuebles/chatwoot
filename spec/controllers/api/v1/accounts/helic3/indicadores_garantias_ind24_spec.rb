# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Indicadores de Garantias por producto (IND-24)', type: :request do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/indicadores/garantias" }

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'producto_sin_registro',
                                        valor: 'Producto no registrado en la migración', unidad: 'texto')
    garantia = Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: Time.zone.local(2026, 3, 1, 12, 0))
    ['Cama Sion', 'Producto no registrado en la migración'].each do |nombre|
      Helic3::GarantiaItem.create!(account: account, garantia: garantia, producto_nombre: nombre)
    end
  end

  it 'responde sin_producto y productos_disponibles aparte del ranking' do
    get url, headers: agent.create_new_auth_token, as: :json

    cuerpo = response.parsed_body
    expect(cuerpo['por_producto']).to eq([{ 'etiqueta' => 'Cama Sion', 'cantidad' => 1 }])
    expect(cuerpo['sin_producto']).to eq(1)
    expect(cuerpo['productos_disponibles']).to eq(['Cama Sion'])
  end

  it 'GET garantias/producto devuelve las garantias del producto con su expediente' do
    get "#{url}/producto", params: { producto: 'Cama Sion' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['detalle'].first).to include('fecha' => '2026-03-01', 'etapa' => 'en_gestion',
                                                             'ticket_id' => ticket.id)
  end

  it 'GET garantias/producto sin producto responde 422' do
    get "#{url}/producto", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'GET garantias/producto exige autenticacion' do
    get "#{url}/producto", params: { producto: 'Cama Sion' }

    expect(response).to have_http_status(:unauthorized)
  end
end
