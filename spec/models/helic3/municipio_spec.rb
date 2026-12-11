# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Municipio do
  before do
    Helic3::MunicipioAlias.delete_all
    described_class.delete_all
    Helic3::Departamento.delete_all
  end

  let(:valle) { Helic3::Departamento.create!(codigo_dane: '76', nombre: 'Valle del Cauca') }

  it 'valida codigo_dane de 5 digitos, presente y unico' do
    described_class.create!(codigo_dane: '76001', nombre: 'Santiago de Cali', departamento: valle)

    expect(described_class.new(codigo_dane: '76001', nombre: 'Duplicado', departamento: valle)).not_to be_valid
    expect(described_class.new(codigo_dane: '7601', nombre: 'Corto', departamento: valle)).not_to be_valid
    expect(described_class.new(nombre: 'Sin codigo', departamento: valle)).not_to be_valid
  end

  it 'requiere un departamento' do
    expect(described_class.new(codigo_dane: '76001', nombre: 'Cali')).not_to be_valid
  end

  it 'scope activos excluye los inactivos (base del selector, CA#4)' do
    activo = described_class.create!(codigo_dane: '76001', nombre: 'Santiago de Cali', departamento: valle)
    described_class.create!(codigo_dane: '76111', nombre: 'Inactivo', departamento: valle, activo: false)

    expect(described_class.activos).to contain_exactly(activo)
  end
end
