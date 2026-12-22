# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Formatos::SubirPlantilla do
  let(:account) { create(:account) }
  let(:formato) { Helic3::Catalogo::Formato.create!(account: account, nombre: 'F', codigo: 'f', posicion: 0) }

  def archivo(nombre, contenido)
    Rack::Test::UploadedFile.new(StringIO.new(contenido), nil, original_filename: nombre)
  end

  def docx(contenido = "PK\x03\x04docx-bytes")
    archivo('plantilla.docx', contenido)
  end

  it 'sube un .docx con marcadores conocidos: ok, borrador, version 1 [CA1]' do
    allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
    allow(Helic3::Formatos::LlenarPlantilla).to receive(:marcadores_de).and_return(%w[CLIENTE RADICADO])

    resultado = described_class.call(formato: formato, archivo: docx, user: nil)

    expect(resultado.ok?).to be(true)
    expect(resultado.plantilla.estado).to eq('borrador')
    expect(resultado.plantilla.version).to eq(1)
    expect(resultado.plantilla.marcadores).to eq(%w[CLIENTE RADICADO])
  end

  it 'acepta una plantilla con los marcadores nuevos de producto [FMT-07]' do
    allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
    allow(Helic3::Formatos::LlenarPlantilla).to receive(:marcadores_de)
      .and_return(%w[PRODUCTO PRODUCTO_DESCRIPCION PRODUCTO_NUEVO])

    resultado = described_class.call(formato: formato, archivo: docx, user: nil)

    expect(resultado.ok?).to be(true)
    expect(resultado.plantilla.marcadores).to contain_exactly('PRODUCTO', 'PRODUCTO_DESCRIPCION', 'PRODUCTO_NUEVO')
  end

  it 'rechaza un marcador desconocido, sugiere el cercano y no guarda nada [CA2]' do
    allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
    allow(Helic3::Formatos::LlenarPlantilla).to receive(:marcadores_de).and_return(%w[CLEINTE])

    resultado = described_class.call(formato: formato, archivo: docx, user: nil)

    expect(resultado.ok?).to be(false)
    expect(resultado.errores.first).to include('{{CLEINTE}}').and include('{{CLIENTE}}')
    expect(formato.plantillas.count).to eq(0)
  end

  it 'rechaza un .xlsx y un PDF renombrado a .docx [CA8]' do
    expect(described_class.call(formato: formato, archivo: archivo('x.xlsx', 'cualquiera'), user: nil).ok?).to be(false)
    expect(described_class.call(formato: formato, archivo: archivo('x.docx', '%PDF-1.7'), user: nil).ok?).to be(false)
  end

  it 'si el Conversor falla devuelve "no se pudo leer el archivo"' do
    allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_raise(Helic3::Formatos::Conversor::Error)

    resultado = described_class.call(formato: formato, archivo: docx, user: nil)

    expect(resultado.ok?).to be(false)
    expect(resultado.errores).to include('no se pudo leer el archivo')
    expect(resultado.motivo).to eq('ilegible')
  end

  describe 'motivo del rechazo [FMT-10]' do
    it 'si la conversion vence el tiempo lo dice, no "no se pudo leer"' do
      allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_raise(Helic3::Formatos::Conversor::TiempoAgotado)

      resultado = described_class.call(formato: formato, archivo: docx, user: nil)

      expect(resultado.motivo).to eq('tiempo_agotado')
      expect(resultado.errores.first).to include('tardó demasiado')
    end

    it 'los marcadores desconocidos traen motivo marcadores' do
      allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
      allow(Helic3::Formatos::LlenarPlantilla).to receive(:marcadores_de).and_return(%w[CLEINTE])

      expect(described_class.call(formato: formato, archivo: docx, user: nil).motivo).to eq('marcadores')
    end

    it 'un archivo que no es .docx trae motivo archivo' do
      expect(described_class.call(formato: formato, archivo: archivo('x.xlsx', 'x'), user: nil).motivo).to eq('archivo')
    end
  end

  it 'permite cero marcadores con advertencia' do
    allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
    allow(Helic3::Formatos::LlenarPlantilla).to receive(:marcadores_de).and_return([])

    resultado = described_class.call(formato: formato, archivo: docx, user: nil)

    expect(resultado.ok?).to be(true)
    expect(resultado.advertencias).not_to be_empty
  end

  describe 'reemplazo del borrador [FMT-11]' do
    before do
      allow(Helic3::Formatos::LlenarPlantilla).to receive(:marcadores_de).and_return(%w[CLIENTE])
    end

    it 'subir dos veces seguidas sin activar deja un solo borrador, el nuevo' do
      allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
      primero = described_class.call(formato: formato, archivo: docx, user: nil).plantilla

      segundo = described_class.call(formato: formato, archivo: docx, user: nil).plantilla

      expect(formato.plantillas.where(estado: 'borrador').pluck(:id)).to eq([segundo.id])
      expect(Helic3::PlantillaFormato.exists?(primero.id)).to be(false)
    end

    it 'si la conversion falla, el borrador anterior se conserva' do
      allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
      primero = described_class.call(formato: formato, archivo: docx, user: nil).plantilla
      allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_raise(Helic3::Formatos::Conversor::Error)

      resultado = described_class.call(formato: formato, archivo: docx, user: nil)

      expect(resultado.ok?).to be(false)
      expect(primero.reload.estado).to eq('borrador')
    end

    it 'no toca la activa ni las retiradas al subir' do
      allow(Helic3::Formatos::Conversor).to receive(:a_fodt).and_return('<office/>')
      activa = formato.plantillas.create!(account: account, version: 1, estado: 'activa', marcadores: [])
      retirada = formato.plantillas.create!(account: account, version: 2, estado: 'retirada', marcadores: [])

      described_class.call(formato: formato, archivo: docx, user: nil)

      expect([activa.reload.estado, retirada.reload.estado]).to eq(%w[activa retirada])
    end
  end
end
