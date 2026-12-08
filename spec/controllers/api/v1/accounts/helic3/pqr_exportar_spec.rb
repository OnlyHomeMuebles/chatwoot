require 'rails_helper'

# BAN-04: Exportar descarga en CSV los expedientes de la vista actual de la
# bandeja (mismos filtros y orden, sin paginar).
RSpec.describe 'Helic3 Bandeja de PQR: exportar (BAN-04)', type: :request do
  let(:account) { create(:account) }
  let(:motivo_garantia) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }
  let(:motivo_logistica) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'error_despacho_entrega') }
  let(:categoria_garantia) { Helic3::Catalogo::Categoria.find_by!(account: account, codigo: 'garantia') }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/pqr/exportar" }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def radicar(motivo)
    Helic3::Casos::Radicar.new(account: account, titulo: 'Caso', motivo_pqr: motivo).call
  end

  def radicados
    CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';', headers: true).pluck('Radicado')
  end

  it 'exige autenticacion' do
    get url

    expect(response).to have_http_status(:unauthorized)
  end

  it 'devuelve un CSV con BOM y ; con todos los expedientes, sin paginar' do
    expedientes = Array.new(26) { radicar(motivo_garantia) }

    get url, headers: agent.create_new_auth_token

    expect(response).to have_http_status(:success)
    expect(response.media_type).to eq('text/csv')
    expect(response.headers['Content-Disposition']).to include("pqr-garantias-#{Helic3::CalendarioHabil.hoy.iso8601}.csv")
    expect(response.body).to start_with("\xEF\xBB\xBFRadicado;")
    expect(radicados).to match_array(expedientes.map(&:numero_radicado))
  end

  it 'sin orden pedido sale por radicado de mayor a menor, como la bandeja (BAN-06)' do
    migrado = radicar(motivo_garantia)
    nuevo = radicar(motivo_garantia)
    migrado.update!(created_at: 1.day.from_now)

    get url, headers: agent.create_new_auth_token

    expect(radicados).to eq([nuevo.numero_radicado, migrado.numero_radicado])
  end

  it 'respeta los filtros y el orden de la bandeja' do
    primero = radicar(motivo_garantia)
    radicar(motivo_logistica)
    segundo = radicar(motivo_garantia)

    get url, params: { categoria_id: categoria_garantia.id, sort: 'radicado', direction: 'asc' },
             headers: agent.create_new_auth_token

    expect(radicados).to eq([primero.numero_radicado, segundo.numero_radicado])
  end
end
