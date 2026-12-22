# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Catalogo::Formato do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }

  it 'usa la tabla helic3_catalogo_formatos' do
    expect(described_class.table_name).to eq('helic3_catalogo_formatos')
  end

  it 'valida nombre y codigo por cuenta (via Comun)' do
    described_class.create!(account: account, nombre: 'A', codigo: 'x', posicion: 0)
    dup = described_class.new(account: account, nombre: 'B', codigo: 'x', posicion: 1)
    expect(dup).not_to be_valid
  end

  it 'la siembra deja los 4 formatos por cuenta, idempotente' do
    Helic3::Catalogo::SeederService.new(account).sembrar!
    Helic3::Catalogo::SeederService.new(account).sembrar!
    expect(described_class.where(account: account).count).to eq(4)
    expect(described_class.where(account: account).pluck(:codigo)).to contain_exactly(
      'cumplimiento_mercancia_reparada', 'visita_tecnica',
      'recoleccion_productos', 'cumplimiento_cambio_devolucion'
    )
  end

  describe 'eliminar [FMT-09]' do
    let(:formato) { described_class.create!(account: account, nombre: 'Acta', codigo: 'acta', activo: false) }

    def version(numero, estado)
      plantilla = formato.plantillas.new(account: account, version: numero, estado: estado)
      plantilla.original.attach(io: StringIO.new('docx'), filename: 'a.docx')
      plantilla.fodt.attach(io: StringIO.new('fodt'), filename: 'a.fodt')
      plantilla.save!
      plantilla
    end

    # igual que Generar: codigo_formato y plantilla_id van en la metadata del documento.
    def generar_documento(cuenta, metadata)
      documento = Helic3::Documento.new(account: cuenta, ticket: create(:ticket, account: cuenta), clase: 'formato',
                                        origen: 'operador', ocurrido_at: Time.current, metadata: metadata)
      documento.archivo.attach(io: StringIO.new('docx'), filename: 'formato.docx')
      documento.save!
    end

    it 'se va con todas sus versiones, incluida la activa, y sin archivos huerfanos' do
      version(1, 'retirada')
      version(2, 'activa')
      version(3, 'borrador')
      blobs = ActiveStorage::Attachment.where(record_type: 'Helic3::PlantillaFormato').pluck(:blob_id)

      perform_enqueued_jobs { formato.reload.destroy! }

      expect(blobs.size).to eq(6)
      expect(Helic3::PlantillaFormato.where(formato_id: formato.id)).to be_empty
      expect(ActiveStorage::Blob.where(id: blobs)).to be_empty
    end

    it 'los procesos que lo sugerian quedan sin sugerencia' do
      proceso = Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'P', codigo: 'p', formato_sugerido: formato)

      formato.destroy!

      expect(proceso.reload.formato_sugerido_id).to be_nil
    end

    it 'con documentos no se elimina, dice cuantos y conserva sus versiones' do
      plantilla = version(1, 'activa')
      2.times { generar_documento(account, codigo_formato: 'acta', plantilla_id: plantilla.id) }

      expect(formato.reload.destroy).to be(false)
      expect(formato.errors.full_messages.to_sentence).to include('2')
      expect(formato.plantillas.count).to eq(1)
    end

    it 'los documentos de otra cuenta con el mismo codigo no cuentan' do
      generar_documento(create(:account), codigo_formato: 'acta')

      expect(formato.destroy).to be_truthy
    end

    it 'un formato activo no se elimina, aunque la copia en memoria diga que no lo esta' do
      formato
      described_class.find(formato.id).update!(activo: true)

      expect(formato.destroy).to be(false)
    end

    it 'un formato de fabrica SIN uso se elimina (FMT-14): el sembrador ya no lo recrea' do
      fabrica = described_class.create!(account: account, nombre: 'V', codigo: 'visita_tecnica', activo: false)

      expect(fabrica.destroy).to be_truthy
    end

    it 'un formato de fabrica CON documentos no se elimina (FMT-14) y dice cuantos' do
      fabrica = described_class.create!(account: account, nombre: 'V', codigo: 'visita_tecnica', activo: false)
      generar_documento(account, codigo_formato: 'visita_tecnica')

      expect(fabrica.destroy).to be(false)
      expect(fabrica.errors.full_messages.to_sentence).to include('1')
    end
  end
end
