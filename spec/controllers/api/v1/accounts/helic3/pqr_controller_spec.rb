require 'rails_helper'

RSpec.describe 'Helic3 Bandeja de PQR (BAN-01)', type: :request do
  let(:account) { create(:account) }
  let(:motivo_garantia) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }
  let(:motivo_logistica) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'error_despacho_entrega') }
  let(:motivo_info) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'informacion_general') }
  let(:categoria_garantia) { Helic3::Catalogo::Categoria.find_by!(account: account, codigo: 'garantia') }
  let(:agent) { create(:user, account: account, role: :agent) }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def radicar(**)
    Helic3::Casos::Radicar.new(account: account, titulo: 'Caso', origen: :humano, **).call
  end

  def get_pqr(query = {})
    get "/api/v1/accounts/#{account.id}/helic3/pqr", params: query,
                                                     headers: agent.create_new_auth_token, as: :json
  end

  it 'exige autenticacion' do
    get "/api/v1/accounts/#{account.id}/helic3/pqr"

    expect(response).to have_http_status(:unauthorized)
  end

  it 'devuelve los expedientes de la cuenta con su total' do
    radicar(motivo_pqr: motivo_garantia)
    radicar(motivo_pqr: motivo_logistica)

    get_pqr

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['meta']['count']).to eq(2)
    expect(response.parsed_body['payload'].size).to eq(2)
  end

  it 'contadores: sin_responder y decisiones_pendientes, sin traer registros (VIS-05)' do
    con_propuesta = radicar(motivo_pqr: motivo_garantia)
    radicar(motivo_pqr: motivo_logistica)
    no_procede = Helic3::Catalogo::Resultado.find_by!(account: account, codigo: 'no_procede_garantia')
    con_propuesta.update!(pqrs_metadata: con_propuesta.pqrs_metadata.merge(
      'resultado_propuesto_id' => no_procede.id,
      'propuesto_at' => Time.current.iso8601,
      'propuesto_por' => 'agente'
    ))

    get "/api/v1/accounts/#{account.id}/helic3/pqr/contadores",
        headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    body = response.parsed_body
    expect(body['sin_responder']).to eq(2)
    expect(body['decisiones_pendientes']).to eq(1)
    expect(body).not_to have_key('payload') # es liviano: no trae la lista
  end

  it 'filtra por categoria' do
    radicar(motivo_pqr: motivo_garantia)
    radicar(motivo_pqr: motivo_logistica)

    get_pqr(categoria_id: categoria_garantia.id)

    payload = response.parsed_body['payload']
    expect(payload.size).to eq(1)
    expect(payload.first['categoria']['codigo']).to eq('garantia')
  end

  it 'combina dos filtros: categoria y responsable' do
    asignado = radicar(motivo_pqr: motivo_garantia)
    asignado.update!(assignee: agent)
    radicar(motivo_pqr: motivo_garantia) # misma categoria pero sin asignar

    get_pqr(categoria_id: categoria_garantia.id, assignee_id: agent.id)

    expect(response.parsed_body['payload'].size).to eq(1)
    expect(response.parsed_body['payload'].first['id']).to eq(asignado.id)
  end

  it 'vencidas=true solo trae las de plazo pasado y sin responder' do
    vencida = radicar(motivo_pqr: motivo_garantia)
    vencida.update!(plazo_respuesta_vence_at: 3.days.ago) # nace sin responder
    radicar(motivo_pqr: motivo_garantia) # al dia

    get_pqr(vencidas: true)

    payload = response.parsed_body['payload']
    expect(payload.size).to eq(1)
    expect(payload.first['id']).to eq(vencida.id)
  end

  it 'q busca por numero de radicado' do
    objetivo = radicar(motivo_pqr: motivo_garantia)
    radicar(motivo_pqr: motivo_garantia)

    get_pqr(q: objetivo.display_id.to_s)

    expect(response.parsed_body['payload'].map { |f| f['id'] }).to include(objetivo.id)
  end

  it 'filtra por tipo' do
    tipo = Helic3::Catalogo::Tipo.find_by!(account: account, codigo: 'peticion')
    radicar(motivo_pqr: motivo_garantia, tipo: tipo)
    radicar(motivo_pqr: motivo_garantia) # sin tipo

    get_pqr(tipo_id: tipo.id)

    payload = response.parsed_body['payload']
    expect(payload.size).to eq(1)
    expect(payload.first['tipo']['codigo']).to eq('peticion')
  end

  it 'filtra por etapa' do
    inicial = Helic3::Catalogo::EtapaPqr.find_by!(account: account, inicial: true)
    otra = Helic3::Catalogo::EtapaPqr.where(account: account, inicial: false).first
    en_inicial = radicar(motivo_pqr: motivo_garantia) # nace en la etapa inicial
    radicar(motivo_pqr: motivo_garantia).update!(etapa: otra)

    get_pqr(etapa_id: inicial.id)

    expect(response.parsed_body['payload'].map { |f| f['id'] }).to eq([en_inicial.id])
  end

  it 'expone dias_habiles_restantes por fila y los umbrales en el meta (para el color)' do
    radicar(motivo_pqr: motivo_garantia)

    get_pqr

    expect(response.parsed_body['payload'].first).to have_key('dias_habiles_restantes')
    expect(response.parsed_body['meta']['umbral_verde']).to eq(8)
    expect(response.parsed_body['meta']['umbral_amarillo']).to eq(3)
  end

  it 'pagina: con 60 sembrados la primera pagina trae 25 y el total es 60' do
    60.times { radicar(motivo_pqr: motivo_garantia) }

    get_pqr

    expect(response.parsed_body['meta']['count']).to eq(60)
    expect(response.parsed_body['payload'].size).to eq(25)
  end

  it 'un expediente de categoria Informacion muestra numero_radicado nulo (Sin radicado)' do
    radicar(motivo_pqr: motivo_info)

    get_pqr

    fila = response.parsed_body['payload'].first
    expect(fila['categoria']['codigo']).to eq('informacion')
    expect(fila['numero_radicado']).to be_nil
  end

  it 'origen=agente solo trae los expedientes que radico el agente (BAN-02)' do
    Helic3::Casos::Radicar.new(account: account, titulo: 'Radicado por el agente', origen: :agente,
                               motivo_pqr: motivo_garantia).call
    radicar(motivo_pqr: motivo_garantia) # origen humano, por defecto

    get_pqr(origen: 'agente')

    payload = response.parsed_body['payload']
    expect(payload.size).to eq(1)
    expect(payload.first['origen']).to eq('agente')
  end

  it 'sin el filtro origen trae expedientes de humano y de agente por igual' do
    Helic3::Casos::Radicar.new(account: account, titulo: 'Del agente', origen: :agente,
                               motivo_pqr: motivo_garantia).call
    radicar(motivo_pqr: motivo_garantia)

    get_pqr

    expect(response.parsed_body['meta']['count']).to eq(2)
  end

  it 'expone conversation_display_id para poder abrir la conversacion real' do
    conversacion = create(:conversation, account: account)
    radicar(motivo_pqr: motivo_garantia, conversation_id: conversacion.id)

    get_pqr

    expect(response.parsed_body['payload'].first['conversation_display_id']).to eq(conversacion.display_id)
  end

  it 'no muestra expedientes de otra cuenta' do
    otra = create(:account)
    Helic3::Catalogo::SeederService.new(otra).sembrar!
    Helic3::Casos::Radicar.new(
      account: otra, titulo: 'Ajeno', origen: :humano,
      motivo_pqr: Helic3::Catalogo::MotivoPqr.find_by!(account: otra, codigo: 'garantia_producto')
    ).call
    radicar(motivo_pqr: motivo_garantia)

    get_pqr

    expect(response.parsed_body['meta']['count']).to eq(1)
  end

  describe 'metrica radicadas (BAN-04)' do
    it 'cuenta el total por radicada_at y el mes por la fecha de radicacion, no por created_at' do
      radicar(motivo_pqr: motivo_garantia)
      radicar(motivo_pqr: motivo_garantia).update!(radicada_at: 2.years.ago) # migrado: created_at de hoy
      radicar(motivo_pqr: motivo_garantia).update!(radicada_at: nil) # nunca paso por Radicar
      radicar(motivo_pqr: motivo_info)

      get_pqr

      metricas = response.parsed_body['meta']['metricas']
      expect(metricas['radicadas']).to eq(2)
      expect(metricas['radicadas_mes']).to eq(1)
    end

    it 'respeta el filtro vigente' do
      radicar(motivo_pqr: motivo_garantia)
      radicar(motivo_pqr: motivo_logistica)

      get_pqr(categoria_id: categoria_garantia.id)

      expect(response.parsed_body['meta']['metricas']['radicadas']).to eq(1)
    end
  end
end
