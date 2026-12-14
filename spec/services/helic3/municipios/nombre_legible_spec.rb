# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Municipios::NombreLegible do
  it 'convierte las mayusculas del DANE a forma legible' do
    expect(described_class.call('SANTIAGO DE CALI')).to eq('Santiago de Cali')
    expect(described_class.call('CARTAGENA DE INDIAS')).to eq('Cartagena de Indias')
    expect(described_class.call('MEDELLÍN')).to eq('Medellín')
  end

  it 'capitaliza la preposicion cuando es la primera palabra' do
    expect(described_class.call('EL PEÑÓN')).to eq('El Peñón')
    expect(described_class.call('LA UNIÓN')).to eq('La Unión')
  end

  it 'conserva las siglas en mayuscula' do
    expect(described_class.call('BOGOTÁ, D.C.')).to eq('Bogotá, D.C.')
  end
end
