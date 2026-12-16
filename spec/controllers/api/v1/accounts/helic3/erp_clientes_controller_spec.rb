# frozen_string_literal: true

require 'rails_helper'

# ERP-08 (endpoint): el wizard consulta un cliente por cedula contra el ERP. El modo lo
# decide Super Admin (ERP-16); aqui se prueba contra el adaptador simulado.
RSpec.describe 'ERP clientes API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }

  # GlobalConfig cachea el modo en Redis: se limpia para que no se filtre a otros specs.
  around do |ejemplo|
    GlobalConfig.clear_cache
    ejemplo.run
    GlobalConfig.clear_cache
  end

  def modo_erp(valor)
    InstallationConfig.create!(name: Helic3::Erp::CLAVE_MODO, value: valor, locked: false)
  end

  def consultar(cedula, modo: 'simulado', headers: agent.create_new_auth_token)
    modo_erp(modo) if modo
    get "/api/v1/accounts/#{account.id}/helic3/erp/clientes/#{cedula}", headers: headers, as: :json
  end

  describe 'GET helic3/erp/clientes/:cedula' do
    it 'exige autenticacion' do
      get "/api/v1/accounts/#{account.id}/helic3/erp/clientes/1032456789"
      expect(response).to have_http_status(:unauthorized)
    end

    it 'CA1/B1: en una sola consulta devuelve el cliente Y sus facturas+productos' do
      consultar('1.032.456.789')

      expect(response).to have_http_status(:success)
      body = response.parsed_body
      expect(body['encontrado']).to be(true)
      expect(body['cliente']).to include('nombre' => 'Ana Ruiz', 'ciudad' => 'Armenia')
      # CIU-04: el front elige la ciudad por municipio del catálogo, así que el endpoint
      # expone municipio_id (nil en el simulado, que no lo puebla) para precargar el selector.
      expect(body['cliente']).to include('cedula', 'telefono', 'email', 'direccion', 'municipio_id')
      # B1: la misma respuesta trae las facturas (antes era un 2do endpoint /facturas).
      lista = body['facturas']
      expect(lista.map { |f| f['numero'] }).to contain_exactly('FV-1001', 'FV-1002')
      con_dos = lista.find { |f| f['numero'] == 'FV-1001' }
      expect(con_dos).to include('fecha', 'total', 'centro_operacion' => 'Armenia Centro')
      expect(con_dos['items'].size).to eq(2)
      expect(con_dos['items'].first).to include('referencia' => 'MIL-200', 'descripcion' => 'Puerta Milano',
                                                'cantidad' => 2, 'valor' => 900_000)
    end

    it 'ERP-18b: cada factura incluye centro_operacion_nombre (nil en simulado, sin lista de Siesa)' do
      consultar('1.032.456.789')

      expect(response.parsed_body['facturas'].first).to have_key('centro_operacion_nombre')
    end

    it 'CA1: encontrado false y facturas vacias para una cedula desconocida' do
      consultar('99999999')

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['encontrado']).to be(false)
      expect(response.parsed_body['facturas']).to eq([])
    end

    it 'responde 422 cedula_invalida para una cedula fuera de rango' do
      consultar('123')

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('cedula_invalida')
    end

    it 'CA2: con el ERP desactivado responde 503 erp_desactivado' do
      consultar('1032456789', modo: nil)

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body['error']).to eq('erp_desactivado')
    end

    it 'cuando el adaptador no esta disponible responde 503 erp_no_disponible' do
      allow(Helic3::Erp).to receive(:adapter).and_raise(Helic3::Erp::NoDisponible)
      consultar('1032456789')

      expect(response).to have_http_status(:service_unavailable)
      expect(response.parsed_body['error']).to eq('erp_no_disponible')
    end
  end

  describe 'GET helic3/catalogos' do
    it 'CA2: incluye erp_habilitado (false cuando el ERP esta desactivado)' do
      get "/api/v1/accounts/#{account.id}/helic3/catalogos", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['erp_habilitado']).to be(false)
    end

    it 'erp_habilitado es true cuando el ERP esta en simulado' do
      modo_erp('simulado')
      get "/api/v1/accounts/#{account.id}/helic3/catalogos", headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['erp_habilitado']).to be(true)
    end
  end

  describe 'POST create con consultado_erp (end-to-end)' do
    before { Helic3::Catalogo::SeederService.new(account).sembrar! }

    let(:motivo) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }

    it 'CA3: radica con consultado_erp y marca erp lo de Siesa, humano lo que el agente corrigio' do
      modo_erp('simulado')
      post "/api/v1/accounts/#{account.id}/helic3/tickets",
           params: { ticket: { title: 'Caso', motivo_pqr_id: motivo.id, consultado_erp: true,
                               numero_orden: 'FV-1001',
                               datos: { cedula: '1032456789', cliente_nombre: 'Ana Ruiz',
                                        cliente_telefono: '3001112233', direccion: 'Correccion 1',
                                        productos: [{ referencia: 'MIL-200' }, { referencia: 'CER-050' }] } } },
           headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      ficha = Helic3::Ticket.find(response.parsed_body['id']).datos
      expect(ficha.fuentes['cliente_nombre']).to eq('erp')
      expect(ficha.fuentes['direccion']).to eq('humano')
      expect(ficha.direccion).to eq('Correccion 1')
      # B3: la compra cruzada contra el cache queda fuente erp, y los dos productos elegidos
      # quedan en la lista de la ficha (futuros items de la garantia).
      expect(ficha.fuentes['factura_numero']).to eq('erp')
      expect(ficha.productos.map { |p| p['referencia'] }).to contain_exactly('MIL-200', 'CER-050')
      expect(ficha.productos.map { |p| p['fuente'] }).to all(eq('erp'))
    end

    # Jhan 2a vuelta #1: con consultado_erp pero sin producto en el selector, lo que el agente
    # escribe en "Compra" NO se puede perder: queda en la ficha con fuente humano.
    it 'con consultado_erp y productos vacios, el producto escrito a mano queda humano' do
      modo_erp('simulado')
      post "/api/v1/accounts/#{account.id}/helic3/tickets",
           params: { ticket: { title: 'Caso', motivo_pqr_id: motivo.id, consultado_erp: true,
                               datos: { cedula: '1032456789', cliente_nombre: 'Ana Ruiz',
                                        cliente_telefono: '3001112233',
                                        producto_nombre: 'Producto fuera de Siesa',
                                        producto_referencia: 'MANUAL-1', productos: [] } } },
           headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      ficha = Helic3::Ticket.find(response.parsed_body['id']).datos
      expect(ficha.producto_nombre).to eq('Producto fuera de Siesa')
      expect(ficha.fuentes['producto_nombre']).to eq('humano')
    end
  end
end
