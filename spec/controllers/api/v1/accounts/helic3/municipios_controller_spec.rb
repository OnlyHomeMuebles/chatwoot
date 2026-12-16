require 'rails_helper'

# CIU-04: catálogo DANE de solo lectura para poblar el selector dependiente depto -> municipio
# del formulario de PQR (y la búsqueda directa de municipio).
RSpec.describe 'Municipios catalogo API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:cali) { Helic3::Municipio.find_by!(codigo_dane: '76001') }

  describe 'GET /api/v1/accounts/{account.id}/helic3/municipios' do
    before do
      Helic3::Municipio.delete_all
      Helic3::Departamento.delete_all
      quindio = Helic3::Departamento.create!(codigo_dane: '63', nombre: 'Quindío')
      valle = Helic3::Departamento.create!(codigo_dane: '76', nombre: 'Valle del Cauca')
      Helic3::Municipio.create!(codigo_dane: '63001', nombre: 'Armenia', departamento: quindio)
      Helic3::Municipio.create!(codigo_dane: '76001', nombre: 'Santiago de Cali', departamento: valle)
      Helic3::Departamento.create!(codigo_dane: '99', nombre: 'Depto Inactivo', activo: false)
      Helic3::Municipio.create!(codigo_dane: '63999', nombre: 'Pueblo Inactivo', departamento: quindio, activo: false)
    end

    context 'when unauthenticated' do
      it 'responde unauthorized' do
        get "/api/v1/accounts/#{account.id}/helic3/municipios"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when authenticated' do
      it 'devuelve los departamentos y municipios activos con su departamento_id' do
        get "/api/v1/accounts/#{account.id}/helic3/municipios",
            headers: agent.create_new_auth_token, as: :json

        expect(response).to have_http_status(:success)
        cuerpo = response.parsed_body
        expect(cuerpo['departamentos'].map { |d| d['nombre'] }).to contain_exactly('Quindío', 'Valle del Cauca')

        municipio = cuerpo['municipios'].find { |m| m['id'] == cali.id }
        expect(municipio['nombre']).to eq('Santiago de Cali')
        expect(municipio['departamento_id']).to eq(cali.departamento_id)
      end

      it 'no incluye municipios ni departamentos inactivos' do
        get "/api/v1/accounts/#{account.id}/helic3/municipios",
            headers: agent.create_new_auth_token, as: :json

        cuerpo = response.parsed_body
        expect(cuerpo['departamentos'].map { |d| d['nombre'] }).not_to include('Depto Inactivo')
        expect(cuerpo['municipios'].map { |m| m['nombre'] }).not_to include('Pueblo Inactivo')
      end
    end
  end
end
