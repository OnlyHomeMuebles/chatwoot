# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::PlantillaFormato do
  let(:account) { create(:account) }
  let(:formato) { Helic3::Catalogo::Formato.create!(account: account, nombre: 'F', codigo: 'f', posicion: 0) }

  def nueva(estado:, version:)
    described_class.create!(account: account, formato: formato, version: version, estado: estado, marcadores: [])
  end

  it 'rechaza un estado invalido' do
    plantilla = described_class.new(account: account, formato: formato, version: 1, estado: 'otro')
    expect(plantilla).not_to be_valid
  end

  it 'no permite dos versiones iguales por formato (indice unico)' do
    nueva(estado: 'borrador', version: 1)
    expect { nueva(estado: 'borrador', version: 1) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it 'no permite dos activas del mismo formato (indice parcial) [CA5]' do
    nueva(estado: 'activa', version: 1)
    expect { nueva(estado: 'activa', version: 2) }.to raise_error(ActiveRecord::RecordNotUnique)
  end

  it 'no borra una activa o retirada; si borra un borrador [CA6]' do
    activa = nueva(estado: 'activa', version: 1)
    expect(activa.destroy).to be_falsey
    borrador = nueva(estado: 'borrador', version: 2)
    expect(borrador.destroy).to be_truthy
  end

  describe 'con documentos generados [FMT-11]' do
    let(:ticket) { create(:ticket, account: account) }

    # igual que Generar: un documento 'formato' con archivo propio y plantilla_id en metadata.
    def generar_documento(plantilla)
      documento = Helic3::Documento.new(account: account, ticket: ticket, clase: 'formato', origen: 'operador',
                                        ocurrido_at: Time.current, metadata: { plantilla_id: plantilla.id })
      documento.archivo.attach(io: StringIO.new('docx'), filename: 'formato.docx')
      documento.save!
    end

    it 'cuenta los documentos que genero cada version' do
      usada = nueva(estado: 'retirada', version: 1)
      sin_uso = nueva(estado: 'retirada', version: 2)
      2.times { generar_documento(usada) }

      expect([usada.documentos_generados, sin_uso.documentos_generados]).to eq([2, 0])
    end

    it 'sin_documentos deja fuera las versiones que generaron documentos' do
      usada = nueva(estado: 'retirada', version: 1)
      sin_uso = nueva(estado: 'retirada', version: 2)
      generar_documento(usada)

      expect(described_class.sin_documentos).to contain_exactly(sin_uso)
    end

    it 'borra una retirada sin documentos, pero no una que los genero' do
      usada = nueva(estado: 'retirada', version: 1)
      sin_uso = nueva(estado: 'retirada', version: 2)
      generar_documento(usada)

      expect(sin_uso.destroy).to be_truthy
      expect(usada.destroy).to be_falsey
      expect(usada.errors[:base].first).to include('1 documento')
    end

    it 'nunca borra la activa, aunque no haya generado documentos' do
      expect(nueva(estado: 'activa', version: 1).destroy).to be_falsey
    end
  end

  it 'scope activa devuelve solo las activas' do
    nueva(estado: 'activa', version: 1)
    nueva(estado: 'borrador', version: 2)
    expect(described_class.activa.count).to eq(1)
  end
end
