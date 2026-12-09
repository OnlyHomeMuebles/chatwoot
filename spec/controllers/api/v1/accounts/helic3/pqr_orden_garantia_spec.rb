require 'rails_helper'

# BAN-03: la bandeja ordena por cualquier columna (en el servidor, porque pagina
# alla) y filtra por el estado y el proceso de la garantia, aparte de la etapa
# de la PQR.
RSpec.describe 'Helic3 Bandeja de PQR: orden y filtro por garantia (BAN-03)', type: :request do
  let(:account) { create(:account) }
  let(:motivo) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Karen Vanegas') }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def proceso(codigo)
    Helic3::Catalogo::ProcesoGarantia.find_by!(account: account, codigo: codigo)
  end

  def radicar(**)
    Helic3::Casos::Radicar.new(account: account, titulo: 'Caso', motivo_pqr: motivo, origen: :humano, **).call
  end

  # Un expediente con garantia: cada producto en el proceso indicado; si todos
  # quedan en terminales, la garantia se cierra como lo hace AvanzarGarantia.
  def con_garantia(*codigos)
    ticket = radicar
    garantia = Helic3::Garantia.create!(account: account, ticket: ticket)
    codigos.each_with_index do |codigo, i|
      item = garantia.items.create!(account: account, producto_nombre: "Producto #{i}")
      item.avanzar_a!(proceso(codigo))
    end
    garantia.reload.cerrar!
    ticket
  end

  def get_pqr(query = {})
    get "/api/v1/accounts/#{account.id}/helic3/pqr", params: query,
                                                     headers: agent.create_new_auth_token, as: :json
  end

  def ids
    response.parsed_body['payload'].pluck('id')
  end

  describe 'filtro por estado de la garantia' do
    let!(:sin_garantia) { radicar }
    let!(:en_proceso) { con_garantia('recoleccion') }
    let!(:finalizada) { con_garantia('entrega_producto') }

    it 'en_proceso trae solo las garantias abiertas, aunque la PQR ya este solucionada' do
      en_proceso.update!(etapa: Helic3::Catalogo::EtapaPqr.find_by!(account: account, codigo: 'solucionado'))

      get_pqr(garantia_estado: 'en_proceso')

      expect(ids).to eq([en_proceso.id])
      expect(response.parsed_body['meta']['count']).to eq(1)
    end

    it 'finalizada trae las cerradas y muestra el proceso con el que cerraron' do
      get_pqr(garantia_estado: 'finalizada')

      expect(ids).to eq([finalizada.id])
      garantia = response.parsed_body['payload'].first['garantia']
      expect(garantia['estado']).to eq('finalizada')
      expect(garantia['proceso']).to eq('Entrega de producto')
      expect(garantia['proceso_codigo']).to eq('entrega_producto')
    end

    it 'sin_garantia trae solo las PQR que no abrieron garantia' do
      get_pqr(garantia_estado: 'sin_garantia')

      expect(ids).to eq([sin_garantia.id])
    end

    it 'un valor desconocido no filtra' do
      get_pqr(garantia_estado: 'cualquiera')

      expect(ids).to contain_exactly(sin_garantia.id, en_proceso.id, finalizada.id)
    end
  end

  it 'filtra por el proceso que muestra la columna (el mas atrasado), no por cualquier producto' do
    visita_y_recoleccion = con_garantia('recoleccion', 'visita_tecnica') # muestra Visita tecnica
    solo_recoleccion = con_garantia('recoleccion')

    get_pqr(garantia_proceso_id: proceso('recoleccion').id)

    expect(ids).to eq([solo_recoleccion.id])
    expect(ids).not_to include(visita_y_recoleccion.id)
  end

  describe 'orden por columna' do
    # BAN-06: lo migrado tiene created_at del dia de la carga, asi que un radicado
    # bajo puede ser el "mas reciente" por created_at. Manda el radicado.
    it 'sin orden pedido va por radicado de mayor a menor, no por created_at, y sin casos de otra cuenta' do
      migrado = radicar
      nuevo = radicar
      migrado.update!(created_at: 1.day.from_now)
      otra = create(:account)
      Helic3::Catalogo::SeederService.new(otra).sembrar!
      ajeno = Helic3::Casos::Radicar.new(
        account: otra, titulo: 'Ajeno', origen: :humano,
        motivo_pqr: Helic3::Catalogo::MotivoPqr.find_by!(account: otra, codigo: 'garantia_producto')
      ).call

      get_pqr
      expect(ids).to eq([nuevo.id, migrado.id])
      expect(ids).not_to include(ajeno.id)

      get_pqr(sort: 'no_existe')
      expect(ids).to eq([nuevo.id, migrado.id])
    end

    it 'sin orden pedido tambien ordena por radicado al buscar (sin ambiguedad con el JOIN)' do
      migrado = radicar
      nuevo = radicar
      migrado.update!(created_at: 1.day.from_now)

      get_pqr(q: 'Caso')

      expect(ids).to eq([nuevo.id, migrado.id])
    end

    it 'en el orden por columna el desempate sigue siendo created_at desc' do
      primero = radicar
      segundo = radicar
      primero.update!(created_at: 1.day.from_now)

      get_pqr(sort: 'motivo', direction: 'asc')

      expect(ids).to eq([primero.id, segundo.id])
    end

    it 'radicado de menor a mayor y de mayor a menor' do
      a = radicar
      b = radicar

      get_pqr(sort: 'radicado', direction: 'asc')
      expect(ids).to eq([a.id, b.id])

      get_pqr(sort: 'radicado', direction: 'desc')
      expect(ids).to eq([b.id, a.id])
    end

    it 'responsable: los sin asignar van al final en las dos direcciones' do
      otro = create(:user, account: account, role: :agent, name: 'Ana Gómez')
      sin_asignar = radicar
      karen = radicar.tap { |t| t.update!(assignee: agent) }
      ana = radicar.tap { |t| t.update!(assignee: otro) }

      get_pqr(sort: 'responsable', direction: 'asc')
      expect(ids).to eq([ana.id, karen.id, sin_asignar.id])

      get_pqr(sort: 'responsable', direction: 'desc')
      expect(ids).to eq([karen.id, ana.id, sin_asignar.id])
    end

    it 'motivo_frecuencia: el motivo mas usado primero, con el desempate de siempre' do
      logistica = Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'error_despacho_entrega')
      unico = radicar(motivo_pqr: logistica)
      primero = radicar
      segundo = radicar

      get_pqr(sort: 'motivo_frecuencia', direction: 'desc')
      expect(ids).to eq([segundo.id, primero.id, unico.id])

      get_pqr(q: 'Caso', sort: 'motivo_frecuencia', direction: 'desc')
      expect(ids).to eq([segundo.id, primero.id, unico.id])
    end

    it 'responsable_frecuencia: cuenta solo los casos de la cuenta y deja los sin asignar al final' do
      ana = create(:user, account: account, role: :agent, name: 'Ana Gómez')
      otra = create(:account)
      create(:account_user, account: otra, user: ana)
      ajenos = Array.new(3) { Helic3::Ticket.create!(account: otra, title: 'Ajeno', assignee: ana) }
      sin_asignar = radicar
      de_ana = radicar.tap { |t| t.update!(assignee: ana) }
      de_karen = Array.new(2) { radicar.tap { |t| t.update!(assignee: agent) } }

      get_pqr(sort: 'responsable_frecuencia', direction: 'desc')

      expect(ids).to eq([de_karen[1].id, de_karen[0].id, de_ana.id, sin_asignar.id])
      expect(ids).not_to include(*ajenos.map(&:id))
    end

    it 'garantia: primero las en proceso por avance del proceso, luego las finalizadas, sin garantia al final' do
      sin_garantia = radicar
      finalizada = con_garantia('garantia_negada')
      en_cambio = con_garantia('cambio_producto')
      en_visita = con_garantia('visita_tecnica')

      get_pqr(sort: 'garantia', direction: 'asc')

      expect(ids).to eq([en_visita.id, en_cambio.id, finalizada.id, sin_garantia.id])
    end

    it 'ordena tambien con el buscador activo (la consulta pasa a eager_load con DISTINCT)' do
      en_visita = con_garantia('visita_tecnica')
      en_cambio = con_garantia('cambio_producto')
      [en_visita, en_cambio].each { |t| t.update!(title: 'Cama Sion') }

      get_pqr(q: 'Sion', sort: 'garantia', direction: 'desc')

      expect(response).to have_http_status(:success)
      expect(ids).to eq([en_cambio.id, en_visita.id])
    end
  end
end
