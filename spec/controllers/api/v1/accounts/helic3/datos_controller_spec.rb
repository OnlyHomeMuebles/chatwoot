require 'rails_helper'

RSpec.describe 'Datos API', type: :request do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:administrator) { create(:user, account: account, role: :administrator) }

  describe 'PATCH /api/v1/accounts/{account.id}/helic3/tickets/{ticket_id}/datos' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when the operator corrects a field' do
      it 'lo guarda con fuente humano y lo devuelve en el JSON' do
        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos",
              params: { datos: { direccion: 'Cra 5 #10-20' } },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:success)
        expect(response.parsed_body['datos']['direccion']['valor']).to eq('Cra 5 #10-20')
        expect(response.parsed_body['datos']['direccion']['fuente']).to eq('humano')
        expect(ticket.reload.datos.fuentes['direccion']).to eq('humano')
      end
    end

    # ERP-18a (CA6): el centro de operación se puede corregir desde la ficha.
    context 'when the operator edits the centro de operacion' do
      it 'guarda centro_operacion_nombre con fuente humano' do
        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos",
              params: { datos: { centro_operacion_nombre: 'OM CALI SUR' } },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:success)
        expect(response.parsed_body['datos']['centro_operacion_nombre']['valor']).to eq('OM CALI SUR')
        expect(ticket.reload.datos.centro_operacion_nombre).to eq('OM CALI SUR')
      end
    end

    # CIU-04: la ciudad se corrige eligiendo un municipio del catálogo, no tecleándola.
    context 'when the operator picks a municipio from the catalog' do
      it 'guarda municipio_id y deriva la ciudad oficial (fuente humano)' do
        quindio = Helic3::Departamento.create!(codigo_dane: '63', nombre: 'Quindío')
        armenia = Helic3::Municipio.create!(codigo_dane: '63001', nombre: 'Armenia', departamento: quindio)

        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos",
              params: { datos: { municipio_id: armenia.id } },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:success)
        ficha = ticket.reload.datos
        expect(ficha.municipio).to eq(armenia)
        expect(ficha.ciudad).to eq('Armenia')
        expect(ficha.fuentes['municipio_id']).to eq('humano')
        expect(ficha.fuentes['ciudad']).to eq('humano')
      end
    end

    # CIU-04: mandar la ciudad en texto suelto no hace nada (no está permitida): el
    # front debe elegir un municipio del catálogo. Blinda el bug que motivó la revisión.
    context 'when the operator sends ciudad as free text' do
      it 'la ignora: la ciudad no se guarda' do
        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos",
              params: { datos: { ciudad: 'Bogotá' } },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:success)
        expect(ticket.reload.datos&.ciudad).to be_nil
      end
    end

    context 'when the detalle_tipificado belongs to another account' do
      it 'responde 404 y no crea la ficha' do
        otra = create(:account)
        ajeno = Helic3::Catalogo::DetalleTipificado.create!(account: otra, nombre: 'x', codigo: 'x')

        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos",
              params: { datos: { detalle_tipificado_id: ajeno.id } },
              headers: administrator.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:not_found)
        expect(ticket.reload.datos).to be_nil
      end
    end

    context 'when it is an agent who is not a participant' do
      it 'no puede editar la ficha (update? = participante)' do
        patch "/api/v1/accounts/#{account.id}/helic3/tickets/#{ticket.id}/datos",
              params: { datos: { direccion: 'X' } },
              headers: agent.create_new_auth_token,
              as: :json

        expect(response).to have_http_status(:unauthorized)
        expect(ticket.reload.datos).to be_nil
      end
    end
  end
end
