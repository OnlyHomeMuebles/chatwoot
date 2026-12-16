# frozen_string_literal: true

require 'rails_helper'

# CIU-03 (Pieza 5): pantalla de Super Admin para normalizar las ciudades de las fichas. Mismo
# patrón que MIG-02: index analiza (solo lee), create aplica en Sidekiq, revertir deshace. Una
# sola corrida en curso por cuenta.
RSpec.describe 'Super Admin · Helic3 Normalización de ciudades', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:account) { create(:account) }

  def nueva_corrida(estado:, conteos: {})
    Helic3::Normalizacion::Corrida.create!(account: account, estado: estado, conteos: conteos)
  end

  describe 'sin sesión de super admin' do
    it 'redirige al login' do
      get "/helic3-admin/normalizaciones?account_id=#{account.id}"

      expect(response).to have_http_status(:redirect)
    end

    it 'redirige a un usuario normal sin crear la corrida' do
      sign_in(create(:user, account: account), scope: :user)

      post "/helic3-admin/normalizaciones?account_id=#{account.id}",
           params: { decisiones: { '0' => { valor: 'BOGOTA', municipio_id: '' } } }

      expect(response).to have_http_status(:redirect)
      expect(Helic3::Normalizacion::Corrida.count).to eq(0)
    end
  end

  describe 'con super admin' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'muestra la pantalla de análisis de ciudades' do
      get "/helic3-admin/normalizaciones?account_id=#{account.id}"

      expect(response).to have_http_status(:success)
      expect(response.body).to include('Normalizar ciudades', 'Ciudad actual')
    end

    it 'muestra el reporte de una corrida completada con el botón de revertir y los conteos' do
      corrida = nueva_corrida(estado: 'completada',
                              conteos: { 'fichas_tocadas' => 3, 'valores_asignados' => 1, 'valores_sin_asignar' => 2 })

      get "/helic3-admin/normalizaciones/#{corrida.id}"

      expect(response).to have_http_status(:success)
      expect(response.body).to include('Valores asignados', 'Valores sin asignar', 'Revertir esta normalización')
    end

    it 'crea la corrida, guarda quién la lanzó y encola el trabajo' do
      expect do
        post "/helic3-admin/normalizaciones?account_id=#{account.id}",
             params: { decisiones: { '0' => { valor: 'BOGOTA', municipio_id: '' } } }
      end.to have_enqueued_job(Helic3::NormalizarCiudadesJob)

      expect(Helic3::Normalizacion::Corrida.last.creada_por_id).to eq(super_admin.id)
    end

    it 'no deja lanzar otra corrida mientras hay una en curso' do
      nueva_corrida(estado: 'aplicando')

      expect do
        post "/helic3-admin/normalizaciones?account_id=#{account.id}",
             params: { decisiones: { '0' => { valor: 'BOGOTA', municipio_id: '' } } }
      end.not_to have_enqueued_job(Helic3::NormalizarCiudadesJob)
      expect(flash[:alert]).to include('en curso')
    end

    it 'revierte una corrida completada y encola el trabajo' do
      corrida = nueva_corrida(estado: 'completada')

      expect do
        post "/helic3-admin/normalizaciones/#{corrida.id}/revertir"
      end.to have_enqueued_job(Helic3::RevertirNormalizacionJob)
      expect(corrida.reload.estado).to eq('revirtiendo')
    end

    it 'no revierte una corrida que no está completada' do
      corrida = nueva_corrida(estado: 'revertida')

      expect do
        post "/helic3-admin/normalizaciones/#{corrida.id}/revertir"
      end.not_to have_enqueued_job(Helic3::RevertirNormalizacionJob)
    end
  end
end
