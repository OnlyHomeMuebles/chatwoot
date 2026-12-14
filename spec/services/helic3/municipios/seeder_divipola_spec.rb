# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Municipios::SeederDivipola do
  # Conteos del CSV descargado el 2026-12-10 (33 deptos, 1122 lugares).
  it 'siembra deptos y municipios del CSV con nombre legible (CA#1)' do
    described_class.sembrar!

    expect(Helic3::Departamento.count).to eq(33)
    expect(Helic3::Municipio.count).to eq(1122)

    cali = Helic3::Municipio.find_by(codigo_dane: '76001')
    expect(cali.nombre).to eq('Santiago de Cali')
    expect(cali.departamento.nombre).to eq('Valle del Cauca')
  end

  it 'es idempotente: correr dos veces no duplica (CA#2)' do
    described_class.sembrar!

    expect { described_class.sembrar! }.not_to change(Helic3::Municipio, :count)
  end

  it 'no modifica ni reactiva un registro que ya existe (CA#3)' do
    described_class.sembrar!
    cali = Helic3::Municipio.find_by(codigo_dane: '76001')
    cali.update!(nombre: 'Cali editado en Super Admin', activo: false)

    described_class.sembrar!

    cali.reload
    expect(cali.nombre).to eq('Cali editado en Super Admin')
    expect(cali.activo).to be(false)
  end
end
