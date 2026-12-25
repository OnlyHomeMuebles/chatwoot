# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261224120000_marca_procede_garantia_aprobacion_humana_helic3.rb')

# RES-01 (seguridad): migracion idempotente que marca procede_garantia con
# aprobacion_humana en las cuentas sembradas ANTES de que el seeder la incluyera
# (SeederService solo crea, no pisa lo existente).
RSpec.describe MarcaProcedeGarantiaAprobacionHumanaHelic3 do
  let(:migration) { described_class.new }
  let(:account) { create(:account) }

  def correr
    migration.suppress_messages { migration.up }
  end

  def crear_resultado(codigo:, aprobacion_humana:)
    Helic3::Catalogo::Resultado.create!(account: account, codigo: codigo, nombre: codigo,
                                        cierra_pqr: true, aprobacion_humana: aprobacion_humana)
  end

  it 'marca procede_garantia que estaba sin aprobacion humana' do
    resultado = crear_resultado(codigo: 'procede_garantia', aprobacion_humana: false)

    correr

    expect(resultado.reload.aprobacion_humana).to be(true)
  end

  it 'correrla dos veces da el mismo resultado (idempotente)' do
    resultado = crear_resultado(codigo: 'procede_garantia', aprobacion_humana: false)

    correr
    correr

    expect(resultado.reload.aprobacion_humana).to be(true)
  end

  it 'no toca otros resultados' do
    con_info = crear_resultado(codigo: 'resuelta_info', aprobacion_humana: false)

    correr

    expect(con_info.reload.aprobacion_humana).to be(false)
  end

  it 'una cuenta sin procede_garantia no falla' do
    crear_resultado(codigo: 'resuelta_info', aprobacion_humana: false)

    expect { correr }.not_to raise_error
  end
end
