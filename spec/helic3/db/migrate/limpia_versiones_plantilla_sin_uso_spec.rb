# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join('db/migrate/20261218120000_limpia_versiones_plantilla_sin_uso.rb')

# FMT-11: la migracion borra solo las retiradas que nunca generaron un documento.
RSpec.describe LimpiaVersionesPlantillaSinUso do
  let(:migration) { described_class.new }
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:formato) { Helic3::Catalogo::Formato.create!(account: account, nombre: 'F', codigo: 'f', posicion: 0) }

  def correr
    migration.suppress_messages { migration.up }
  end

  def version(numero, estado)
    plantilla = formato.plantillas.new(account: account, version: numero, estado: estado, marcadores: [])
    plantilla.original.attach(io: StringIO.new('docx'), filename: 'p.docx')
    plantilla.save!
    plantilla
  end

  def generar_documento(plantilla)
    documento = Helic3::Documento.new(account: account, ticket: ticket, clase: 'formato', origen: 'operador',
                                      ocurrido_at: Time.current, metadata: { plantilla_id: plantilla.id })
    documento.archivo.attach(io: StringIO.new('docx'), filename: 'formato.docx')
    documento.save!
  end

  it 'elimina las retiradas sin documentos y conserva el resto' do
    con_uso = version(1, 'retirada')
    version(2, 'retirada')
    version(3, 'activa')
    version(4, 'borrador')
    generar_documento(con_uso)

    correr

    expect(formato.plantillas.order(:version).pluck(:version, :estado))
      .to eq([[1, 'retirada'], [3, 'activa'], [4, 'borrador']])
  end

  it 'borra tambien su archivo, sin dejar huerfanos' do
    sin_uso = version(1, 'retirada')
    blob_id = sin_uso.original.blob.id

    perform_enqueued_jobs { correr }

    expect(ActiveStorage::Blob.exists?(blob_id)).to be(false)
  end

  it 'es idempotente: una segunda corrida no cambia nada' do
    version(1, 'retirada')
    correr

    expect { correr }.not_to change(Helic3::PlantillaFormato, :count)
  end

  it 'los documentos ya generados siguen ahi' do
    con_uso = version(1, 'retirada')
    generar_documento(con_uso)

    expect { correr }.not_to change(Helic3::Documento, :count)
  end
end
