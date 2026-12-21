# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 admin formatos (FMT-02)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:formato) do
    Helic3::Catalogo::Formato.create!(account: account, nombre: 'Visita', codigo: 'visita_tecnica', posicion: 0)
  end

  it 'un agente puede listar los formatos con sus versiones' do
    formato.plantillas.create!(account: account, version: 1, estado: 'activa', marcadores: %w[CLIENTE])

    get "/api/v1/accounts/#{account.id}/helic3/admin/formatos", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body.first['codigo']).to eq('visita_tecnica')
    expect(response.parsed_body.first['versiones'].first['estado']).to eq('activa')
  end

  it 'dice lo necesario para ofrecer eliminarlo: de fabrica, documentos y procesos [FMT-09]' do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita', codigo: 'p', formato_sugerido: formato)

    get "/api/v1/accounts/#{account.id}/helic3/admin/formatos", headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body.first).to include('de_fabrica' => true, 'documentos_generados' => 0,
                                                  'procesos_sugeridos' => ['Visita'])
  end

  it 'cada version dice quien la subio, cuando y cuantos documentos genero [FMT-13]' do
    retirada = formato.plantillas.create!(account: account, version: 1, estado: 'retirada', subido_por_nombre: 'Karen')
    formato.plantillas.create!(account: account, version: 2, estado: 'activa')
    documento = Helic3::Documento.new(account: account, ticket: create(:ticket, account: account), clase: 'formato',
                                      origen: 'operador', ocurrido_at: Time.current, metadata: { plantilla_id: retirada.id })
    documento.archivo.attach(io: StringIO.new('docx'), filename: 'f.docx')
    documento.save!

    get "/api/v1/accounts/#{account.id}/helic3/admin/formatos", headers: agent.create_new_auth_token, as: :json

    versiones = response.parsed_body.first['versiones']
    expect(versiones.pluck('version', 'documentos')).to eq([[2, 0], [1, 1]])
    expect(versiones.last).to include('subido_por' => 'Karen', 'subida_at' => be_present)
  end

  it 'devuelve el diccionario de marcadores' do
    get "/api/v1/accounts/#{account.id}/helic3/admin/formatos/marcadores",
        headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to have_key('CLIENTE')
  end
end
