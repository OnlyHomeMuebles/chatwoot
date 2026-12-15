# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Cargas de devoluciones (IND-27)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/helic3/cargas" }
  let(:contenido) do
    "Devoluciones 2026\nNOMBRE,VALOR DE DEVOLUCION,MES DE DEVOLUCION,MES DE FACTURACION,TIENDA,MOTIVO\nAna,1000,Enero,,AXM,Otro\n"
  end

  def archivo_csv(texto = contenido)
    Rack::Test::UploadedFile.new(StringIO.new(texto), 'text/csv', original_filename: 'devoluciones.csv')
  end

  it 'validar encuentra el encabezado debajo del titulo y cuenta los registros' do
    post "#{url}/validar", params: { tipo: 'devoluciones', archivo: archivo_csv }, headers: admin.create_new_auth_token

    expect(response.parsed_body).to include('registros' => 1, 'faltantes' => [])
  end

  it 'crea la carga con su año y el job guarda las devoluciones' do
    admin

    perform_enqueued_jobs do
      post url, params: { tipo: 'devoluciones', modo: 'sobrescribir', anio: 2025, archivo: archivo_csv },
                headers: admin.create_new_auth_token
    end

    expect(response.parsed_body).to include('tipo' => 'devoluciones', 'anio' => 2025, 'tiendas_sin_casar' => [])
    expect(Helic3::Carga.sole).to have_attributes(estado: 'completado', filas_insertadas: 1)
    expect(Helic3::DevolucionDinero.sole).to have_attributes(anio: 2025, mes_devolucion: 1, tienda: 'AXM')
  end

  it 'sin año valido responde 422 y no crea la carga' do
    [nil, 'abc', 1999].each do |anio|
      post url, params: { tipo: 'devoluciones', modo: 'sobrescribir', anio: anio, archivo: archivo_csv }.compact,
                headers: admin.create_new_auth_token

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('anio invalido o faltante')
    end
    expect(Helic3::Carga.count).to eq(0)
  end

  it 'sin las columnas del Excel de devoluciones responde 422 nombrandolas' do
    post url, params: { tipo: 'devoluciones', modo: 'anexar', anio: 2026, archivo: archivo_csv("NOMBRE,TIENDA\nAna,AXM\n") },
              headers: admin.create_new_auth_token

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('VALOR DE DEVOLUCION')
  end
end
