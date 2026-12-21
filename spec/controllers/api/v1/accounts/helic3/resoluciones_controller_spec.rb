require 'rails_helper'

RSpec.describe 'Resoluciones API', type: :request do
  let(:account) { create(:account) }
  let(:resultado) do
    Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Resuelta con información',
                                        codigo: 'resuelta_info', cierra_pqr: true)
  end
  let(:ticket) { create(:ticket, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:administrator) { create(:user, account: account, role: :administrator) }

  # la etapa que detiene el reloj debe existir en la BD: responder! la busca con
  # find_by!. No se referencia por nombre en los tests, va en un before.
  before do
    Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Solucionado', codigo: 'solucionado',
                                       detiene_reloj: true)
  end

  describe 'POST /api/v1/accounts/{account.id}/helic3/tickets/{ticket_id}/resolucion' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an administrator' do
      it 'resuelve el expediente: detiene el reloj y devuelve el detalle' do
        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: resultado.id },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(response.parsed_body['reloj_detenido']).to be(true)
        expect(ticket.reload.respondida_at).to be_present
        expect(ticket.resultado).to eq(resultado)
      end

      it 'un resultado de otra cuenta responde 404 y no modifica el expediente' do
        otra = create(:account)
        ajeno = Helic3::Catalogo::Resultado.create!(account: otra, nombre: 'x', codigo: 'x',
                                                    cierra_pqr: true)

        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: ajeno.id },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:not_found)
        expect(ticket.reload.respondida_at).to be_nil
      end
    end

    context 'when the result opens a warranty (GAR-02)' do
      let(:procede) do
        Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                            codigo: 'procede_garantia', cierra_pqr: true,
                                            abre_garantia: true)
      end
      let!(:visita) do
        Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica',
                                                  codigo: 'visita_tecnica', posicion: 0)
      end
      let(:manizales) do
        Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Manizales',
                                                  codigo: 'manizales', tecnico_propio: true,
                                                  origen_ruta: 'visita_tecnica')
      end

      before do
        { plazo_total_garantia: 30, umbral_verde_garantia: 15, umbral_amarillo_garantia: 5 }.each do |clave, valor|
          Helic3::Catalogo::Parametro.create!(account: account, clave: clave.to_s,
                                              valor: valor.to_s, unidad: 'dias_habiles')
        end
      end

      it 'crea el radicado de garantia y lo devuelve en el JSON' do
        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: procede.id,
                       garantia: { cobertura_ciudad_id: manizales.id,
                                   items: [{ producto_nombre: 'Sofá' }] } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(response.parsed_body['garantia']).to be_present
        expect(response.parsed_body['garantia']['items'].first['producto_nombre']).to eq('Sofá')
        expect(ticket.reload.garantia.items.first.proceso).to eq(visita)
      end

      it 'un resultado que abre garantia SIN datos responde 422 y no resuelve' do
        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: procede.id },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body['codigo']).to eq('faltan_datos_garantia') # GAR-10
        expect(ticket.reload.garantia).to be_nil
        expect(ticket.respondida_at).to be_nil
      end

      it 'abre la garantia con varios productos desde el panel (GAR-05)' do
        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: procede.id,
                       garantia: { cobertura_ciudad_id: manizales.id,
                                   items: [{ producto_nombre: 'Sofá' }, { producto_nombre: 'Nochero' }] } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(ticket.reload.garantia.items.pluck(:producto_nombre)).to contain_exactly('Sofá', 'Nochero')
      end

      it 'con productos pero SIN ciudad responde 422 y no crea garantia (GAR-05)' do
        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: procede.id,
                       garantia: { items: [{ producto_nombre: 'Sofá' }] } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body).to include('codigo' => 'falta_ciudad', 'error' => /ciudad de cobertura/) # GAR-10
        expect(ticket.reload.garantia).to be_nil
      end

      it 'un motivo de PQR que nunca abre garantia responde 422, no un 500 crudo' do
        categoria = Helic3::Catalogo::Categoria.create!(account: account, nombre: 'Retracto',
                                                        codigo: 'retracto')
        retracto = Helic3::Catalogo::MotivoPqr.create!(account: account, categoria: categoria,
                                                       nombre: 'Retracto de compra',
                                                       codigo: 'retracto_compra', abre_garantia: :nunca)
        ticket.update!(motivo_pqr: retracto)

        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: procede.id,
                       garantia: { cobertura_ciudad_id: manizales.id,
                                   items: [{ producto_nombre: 'Sofá' }] } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.parsed_body).to include('codigo' => 'motivo_no_abre', 'motivo_nombre' => 'Retracto de compra')
        expect(ticket.reload.garantia).to be_nil
      end

      it 'el aviso nombra el motivo REAL del caso, no un ejemplo fijo [GAR-10]' do
        categoria = Helic3::Catalogo::Categoria.create!(account: account, nombre: 'Servicio', codigo: 'servicio')
        otro = Helic3::Catalogo::MotivoPqr.create!(account: account, categoria: categoria,
                                                   nombre: 'Demora en entrega',
                                                   codigo: 'demora_entrega', abre_garantia: :nunca)
        ticket.update!(motivo_pqr: otro)

        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: procede.id,
                       garantia: { cobertura_ciudad_id: manizales.id,
                                   items: [{ producto_nombre: 'Sofá' }] } },
             headers: administrator.create_new_auth_token,
             as: :json

        expect(response.parsed_body['motivo_nombre']).to eq('Demora en entrega')
        expect(response.parsed_body['error']).to include('Demora en entrega')
        expect(response.parsed_body['error']).not_to include('Retracto')
      end
    end

    context 'when the resultado requires admin (the seeded default)' do
      it 'un agente asignado al expediente NO puede firmarlo' do
        # resultado nace con requiere_admin: true (default de la migracion)
        ticket.update!(assignee: agent)

        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: resultado.id },
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(ticket.reload.respondida_at).to be_nil
      end
    end

    context 'when the resultado does not require admin' do
      it 'un agente asignado al expediente SI puede firmarlo' do
        resultado.update!(requiere_admin: false)
        ticket.update!(assignee: agent)

        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: resultado.id },
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(ticket.reload.resultado).to eq(resultado)
      end

      it 'un agente ajeno al expediente NO puede firmarlo (la puerta general cierra)' do
        resultado.update!(requiere_admin: false)
        # el agente no es ni creador ni asignado: no pasa admin_or_ticket_participant?

        post "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/resolucion",
             params: { resultado_id: resultado.id },
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(ticket.reload.respondida_at).to be_nil
      end
    end
  end

  describe 'la puerta falsa quedo cerrada (RES-01)' do
    # con ADMINISTRADOR a proposito: un admin pasa la autorizacion de update?, asi
    # que si resultado_id sigue nulo es porque update_params NO lo permite (lo que
    # queremos probar), no porque la autorizacion lo bloqueo.
    it 'un PATCH con resultado_id NO resuelve el expediente' do
      patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}",
            params: { ticket: { resultado_id: resultado.id } },
            headers: administrator.create_new_auth_token,
            as: :json

      expect(ticket.reload.resultado_id).to be_nil
      expect(ticket.respondida_at).to be_nil
    end
  end
end
