# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Departamento do
  # La siembra deja 33 deptos en la BD de test; limpiamos dentro de la transaccion
  # del ejemplo (rollback los restaura) para contar solo lo que crea cada prueba.
  before do
    Helic3::MunicipioAlias.delete_all
    Helic3::Municipio.delete_all
    described_class.delete_all
  end

  it 'valida codigo_dane de 2 digitos, presente y unico' do
    described_class.create!(codigo_dane: '76', nombre: 'Valle del Cauca')

    expect(described_class.new(codigo_dane: '76', nombre: 'Duplicado')).not_to be_valid
    expect(described_class.new(codigo_dane: '7', nombre: 'Un digito')).not_to be_valid
    expect(described_class.new(nombre: 'Sin codigo')).not_to be_valid
  end

  it 'scope activos excluye los inactivos' do
    activo = described_class.create!(codigo_dane: '11', nombre: 'Bogotá, D.C.')
    described_class.create!(codigo_dane: '05', nombre: 'Antioquia', activo: false)

    expect(described_class.activos).to contain_exactly(activo)
  end

  it 'no se puede borrar un departamento con municipios (restrict_with_error)' do
    depto = described_class.create!(codigo_dane: '76', nombre: 'Valle del Cauca')
    Helic3::Municipio.create!(codigo_dane: '76001', nombre: 'Santiago de Cali', departamento: depto)

    expect(depto.destroy).to be_falsey
    expect(described_class.exists?(depto.id)).to be(true)
  end
end
