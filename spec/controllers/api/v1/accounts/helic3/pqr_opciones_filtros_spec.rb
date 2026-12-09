require 'rails_helper'

# BAN-07: GET helic3/pqr/filtros devuelve, por filtro, sus opciones y cuantos
# casos tiene cada una con los demas filtros activos (menos el propio).
RSpec.describe 'Helic3 Bandeja de PQR: opciones y conteos de los filtros (BAN-07)', type: :request do
  let(:account) { create(:account) }
  let(:otra) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Karen') }
  let(:motivo) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }
  let(:motivo_logistica) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'error_despacho_entrega') }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/pqr/filtros" }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def radicar(**)
    Helic3::Casos::Radicar.new(account: account, titulo: 'Caso', motivo_pqr: motivo, origen: :humano, **).call
  end

  def ficha(ticket, **)
    Helic3::TicketDato.find_or_initialize_by(ticket: ticket).update!(account: account, **)
    ticket
  end

  def ajeno(**datos)
    ticket = Helic3::Ticket.create!(account: otra, title: 'Ajeno')
    Helic3::TicketDato.create!(account: otra, ticket: ticket, **datos)
  end

  def opciones(query = {})
    get url, params: query, headers: agent.create_new_auth_token
    response.parsed_body
  end

  def conteo(lista, valor)
    lista.find { |opcion| opcion['value'] == valor }&.fetch('count')
  end

  it 'exige autenticacion' do
    get url

    expect(response).to have_http_status(:unauthorized)
  end

  it 'responde una clave por filtro y el total con los filtros aplicados' do
    radicar
    radicar(motivo_pqr: motivo_logistica)

    body = opciones(motivo_pqr_id: motivo.id)

    expect(body.keys).to include(
      'total', 'categoria_id', 'tipo_id', 'etapa_id', 'motivo_pqr_id', 'detalle_tipificado_id', 'assignee_id',
      'garantia_estado', 'garantia_proceso_id', 'plazo', 'ciudad', 'centro_operacion', 'canal', 'creado_por', 'amparo'
    )
    expect(body['total']).to eq(1)
  end

  it 'cada filtro cuenta sin si mismo: elegir una ciudad no deja las otras en cero' do
    ficha(radicar, ciudad: 'Armenia')
    ficha(radicar, ciudad: 'Armenia')
    ficha(radicar(motivo_pqr: motivo_logistica), ciudad: 'Pereira')

    body = opciones(ciudad: 'Armenia')

    expect(body['total']).to eq(2)
    expect(conteo(body['ciudad'], 'Armenia')).to eq(2)
    expect(conteo(body['ciudad'], 'Pereira')).to eq(1)
    # los demas filtros si quedan acotados por la ciudad elegida
    expect(conteo(body['motivo_pqr_id'], motivo.id)).to eq(2)
    expect(conteo(body['motivo_pqr_id'], motivo_logistica.id)).to eq(0)
  end

  it 'ciudades y centros: valores distintos de la cuenta, sin repetir por mayusculas o espacios (rotulo: la forma mas usada)' do
    ficha(radicar, ciudad: 'Armenia', centro_operacion_nombre: 'OM NEIVA')
    ficha(radicar, ciudad: 'Armenia  ', centro_operacion_nombre: 'OM NEIVA')
    ficha(radicar, ciudad: ' armenia ', centro_operacion_nombre: 'om  neiva')
    ficha(radicar, ciudad: 'Bogotá D.C.')
    ficha(radicar, ciudad: '')
    ajeno(ciudad: 'Cali', centro_operacion_nombre: 'OM CALI')

    body = opciones

    expect(body['ciudad'].pluck('label')).to eq(['Armenia', 'Bogotá D.C.'])
    expect(conteo(body['ciudad'], 'Armenia')).to eq(3)
    expect(body['centro_operacion'].pluck('value')).to eq(['OM NEIVA'])
    expect(conteo(body['centro_operacion'], 'OM NEIVA')).to eq(3)
  end

  it 'ciudades: la misma con y sin tilde es una sola opcion con la suma (BAN-12)' do
    ficha(radicar, ciudad: 'Jamundí')
    ficha(radicar, ciudad: 'Jamundí')
    ficha(radicar, ciudad: 'JAMUNDI')

    body = opciones

    expect(body['ciudad'].pluck('label')).to eq(['Jamundí'])
    expect(conteo(body['ciudad'], 'Jamundí')).to eq(3)
  end

  it 'las opciones de catalogo son solo las activas, en el orden de su posicion' do
    radicar
    Helic3::Catalogo::MotivoPqr.where(account: account).where.not(id: motivo.id).first.update!(activo: false)

    body = opciones
    activos = Helic3::Catalogo::MotivoPqr.where(account: account, activo: true).order(:posicion)

    expect(body['motivo_pqr_id'].pluck('value')).to eq(activos.pluck(:id))
    expect(body['motivo_pqr_id'].pluck('label')).to eq(activos.pluck(:nombre))
    expect(conteo(body['motivo_pqr_id'], motivo.id)).to eq(1)
  end

  describe 'catalogos inactivos (BAN-12)' do
    it 'una categoria inactiva con casos se sigue ofreciendo con su conteo; sin casos, no' do
      radicar
      radicar
      con_casos = motivo.categoria
      sin_casos = Helic3::Catalogo::Categoria.where(account: account).where.not(id: con_casos.id).first
      [con_casos, sin_casos].each { |categoria| categoria.update!(activo: false) }

      body = opciones(motivo_pqr_id: motivo_logistica.id)

      expect(conteo(body['categoria_id'], con_casos.id)).to eq(0)
      expect(conteo(opciones['categoria_id'], con_casos.id)).to eq(2)
      expect(body['categoria_id'].pluck('value')).not_to include(sin_casos.id)
    end

    it 'un detalle tipificado inactivo con casos se sigue ofreciendo; sin casos, no' do
      con_casos, sin_casos = Helic3::Catalogo::DetalleTipificado.where(account: account).first(2)
      ficha(radicar, detalle_tipificado_id: con_casos.id)
      [con_casos, sin_casos].each { |detalle| detalle.update!(activo: false) }

      body = opciones

      expect(conteo(body['detalle_tipificado_id'], con_casos.id)).to eq(1)
      expect(body['detalle_tipificado_id'].pluck('value')).not_to include(sin_casos.id)
    end

    it 'un proceso de garantia inactivo con casos se sigue ofreciendo; sin casos, no' do
      con_casos, sin_casos = Helic3::Catalogo::ProcesoGarantia.where(account: account).first(2)
      garantia = Helic3::Garantia.create!(account: account, ticket: radicar)
      garantia.items.create!(account: account, producto_nombre: 'Puerta').avanzar_a!(con_casos)
      [con_casos, sin_casos].each { |proceso| proceso.update!(activo: false) }

      body = opciones

      expect(conteo(body['garantia_proceso_id'], con_casos.id)).to eq(1)
      expect(body['garantia_proceso_id'].pluck('value')).not_to include(sin_casos.id)
    end
  end

  it 'listas fijas: cada opcion cuenta con la misma regla del filtro' do
    radicar(origen: :agente)
    radicar
    radicar.tap { |t| Helic3::Garantia.create!(account: account, ticket: t) }

    body = opciones

    expect(body['creado_por']).to contain_exactly(
      { 'value' => 'agente', 'label' => nil, 'count' => 1 },
      { 'value' => 'asesor', 'label' => nil, 'count' => 2 },
      { 'value' => 'migrado', 'label' => nil, 'count' => 0 }
    )
    expect(conteo(body['canal'], 'manual')).to eq(3)
    expect(conteo(body['garantia_estado'], 'con_garantia')).to eq(1)
    expect(conteo(body['garantia_estado'], 'sin_garantia')).to eq(2)
    expect(body['plazo'].pluck('value')).to eq(%w[vencida vence_pronto en_plazo respondida_en_plazo respondida_fuera_plazo])
  end

  it 'sin el umbral sembrado no ofrece "vence pronto"' do
    Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'umbral_amarillo_pqr').destroy!

    expect(opciones['plazo'].pluck('value')).not_to include('vence_pronto')
  end

  it 'responsables: sin asignar primero y los agentes de la cuenta, nunca los de otra' do
    radicar.update!(assignee: agent)
    radicar
    create(:user, account: otra, name: 'Ajeno')

    body = opciones

    expect(body['assignee_id'].first).to eq({ 'value' => 'sin_asignar', 'label' => nil, 'count' => 1 })
    expect(body['assignee_id'].pluck('label')).to eq([nil, 'Karen'])
    expect(conteo(body['assignee_id'], agent.id)).to eq(1)
  end

  it 'no cuenta expedientes de otra cuenta' do
    ficha(radicar, ciudad: 'Armenia')
    ajeno(ciudad: 'Armenia')

    body = opciones

    expect(body['total']).to eq(1)
    expect(conteo(body['ciudad'], 'Armenia')).to eq(1)
    expect(conteo(body['canal'], 'manual')).to eq(1)
  end
end
