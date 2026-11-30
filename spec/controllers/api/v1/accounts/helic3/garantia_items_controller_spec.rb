require 'rails_helper'

RSpec.describe 'Garantia items API', type: :request do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:garantia) { Helic3::Garantia.create!(account: account, ticket: ticket) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:administrator) { create(:user, account: account, role: :administrator) }

  let(:visita) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica',
                                              codigo: 'visita_tecnica', posicion: 0)
  end
  let(:entrega) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Entrega de producto',
                                              codigo: 'entrega_producto', posicion: 2, es_terminal: true)
  end
  let(:item) { garantia.items.create!(account: account, producto_nombre: 'Sofá', proceso: visita) }

  # el JSON de respuesta trae la garantia, cuyo presupuesto lee los umbrales del
  # semaforo del catalogo (ambito garantia): sin ellos el serializador revienta.
  before do
    { plazo_total_garantia: 30, umbral_verde_garantia: 15, umbral_amarillo_garantia: 5 }.each do |clave, valor|
      Helic3::Catalogo::Parametro.create!(account: account, clave: clave.to_s,
                                          valor: valor.to_s, unidad: 'dias_habiles')
    end
  end

  def path(garantia_id: garantia.id, item_id: item.id)
    "/api/v1/accounts/#{account.id}/helic3/garantias/#{garantia_id}/items/#{item_id}"
  end

  describe 'PATCH /api/v1/accounts/{account.id}/helic3/garantias/{garantia_id}/items/{id}' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        patch path

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when an administrator advances the product to a terminal process' do
      it 'sella el producto, cierra el radicado con su observacion y lo devuelve en el JSON' do
        patch path,
              params: { proceso_id: entrega.id, observacion: 'Entregado y firmado.' },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:success)
        expect(item.reload.proceso).to eq(entrega)
        expect(garantia.reload.cerrada_at).to be_present
        expect(garantia.observacion_cierre).to eq('Entregado y firmado.')
        expect(response.parsed_body['garantia']['observacion_cierre']).to eq('Entregado y firmado.')
      end

      # COR-02: el aviso al cliente necesita saber QUIEN avanzo el proceso
      # (bitacora EVT-01), no solo que avanzo.
      it 'registra el evento proceso_avanzado con el administrador como actor' do
        patch path,
              params: { proceso_id: entrega.id, observacion: 'Entregado y firmado.' },
              headers: administrator.create_new_auth_token,
              as: :json

        evento = Helic3::Evento.find_by!(ticket: ticket, tipo: 'proceso_avanzado')
        expect(evento.actor).to eq(administrator)
        expect(evento.origen).to eq('humano')
      end
    end

    # GAR-08: cerrar el radicado sin observacion -> 422 y el producto no se mueve.
    context 'when the movement closes the warranty without observacion' do
      it 'responde 422 y el producto sigue en su proceso (no cierra)' do
        patch path,
              params: { proceso_id: entrega.id },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(item.reload.proceso).to eq(visita)
        expect(garantia.reload.cerrada_at).to be_nil
        expect(Helic3::Evento.where(ticket: ticket)).to be_empty # tampoco sale correo
      end
    end

    context 'when the proceso belongs to another account' do
      it 'responde 404 y no cambia el producto' do
        otra = create(:account)
        ajeno = Helic3::Catalogo::ProcesoGarantia.create!(account: otra, nombre: 'x', codigo: 'x',
                                                          posicion: 0, es_terminal: true)

        patch path,
              params: { proceso_id: ajeno.id },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:not_found)
        expect(item.reload.proceso).to eq(visita)
      end
    end

    context 'when an agent is not a participant of the expediente' do
      it 'no puede avanzar el proceso (update? = participante)' do
        patch path,
              params: { proceso_id: entrega.id },
              headers: agent.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(item.reload.proceso).to eq(visita)
      end
    end
  end
end
