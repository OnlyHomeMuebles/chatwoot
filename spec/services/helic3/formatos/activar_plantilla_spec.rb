# frozen_string_literal: true

require 'rails_helper'

# FMT-11: al activar una version se limpian las demas. Las que nunca generaron un
# documento se eliminan; las que si, quedan retiradas como constancia (SIC).
RSpec.describe Helic3::Formatos::ActivarPlantilla do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:ticket) { create(:ticket, account: account) }
  let(:formato) { Helic3::Catalogo::Formato.create!(account: account, nombre: 'F', codigo: 'f', posicion: 0) }

  def version(numero, estado)
    formato.plantillas.create!(account: account, version: numero, estado: estado, marcadores: [])
  end

  def generar_documento(plantilla)
    documento = Helic3::Documento.new(account: account, ticket: ticket, clase: 'formato', origen: 'operador',
                                      ocurrido_at: Time.current, metadata: { plantilla_id: plantilla.id })
    documento.archivo.attach(io: StringIO.new('docx'), filename: 'formato.docx')
    documento.save!
  end

  def activar(plantilla)
    described_class.call(plantilla: plantilla, user: user)
  end

  it 'deja activa la nueva y guarda quien y cuando la activo' do
    nueva = version(1, 'borrador')

    activar(nueva)

    expect(nueva.reload).to have_attributes(estado: 'activa', activada_por_id: user.id)
    expect(nueva.activada_at).to be_present
  end

  it 'elimina la activa anterior si nunca genero documentos' do
    anterior = version(1, 'activa')
    activar(version(2, 'borrador'))

    expect(Helic3::PlantillaFormato.exists?(anterior.id)).to be(false)
  end

  it 'retira la activa anterior si genero documentos' do
    anterior = version(1, 'activa')
    generar_documento(anterior)
    activar(version(2, 'borrador'))

    expect(anterior.reload.estado).to eq('retirada')
  end

  it 'limpia tambien las retiradas viejas sin uso y conserva las que generaron documentos' do
    con_uso = version(1, 'retirada')
    sin_uso = version(2, 'retirada')
    generar_documento(con_uso)
    version(3, 'activa')

    activar(version(4, 'borrador'))

    expect(formato.plantillas.order(:version).pluck(:version, :estado)).to eq([[1, 'retirada'], [4, 'activa']])
    expect(Helic3::PlantillaFormato.exists?(sin_uso.id)).to be(false)
  end

  it 'no toca un borrador pendiente al volver a una retirada (FMT-13)' do
    retirada = version(1, 'retirada')
    generar_documento(retirada)
    version(2, 'activa')
    borrador = version(3, 'borrador')

    activar(retirada)

    expect(retirada.reload.estado).to eq('activa')
    expect(borrador.reload.estado).to eq('borrador')
  end

  # carrera con Generar: entre la consulta y el borrado otra peticion le genera un
  # documento. Se vuelve a contar con la fila bloqueada y se conserva, sin 500.
  it 'conserva una versión que ganó un documento justo antes de borrarla' do
    anterior = version(1, 'activa')
    allow_any_instance_of(Helic3::PlantillaFormato).to receive(:documentos_generados).and_return(1) # rubocop:disable RSpec/AnyInstance

    expect { activar(version(2, 'borrador')) }.not_to raise_error
    expect(anterior.reload.estado).to eq('retirada')
  end

  it 'no toca las versiones de otro formato' do
    otro = Helic3::Catalogo::Formato.create!(account: account, nombre: 'O', codigo: 'o', posicion: 1)
    ajena = otro.plantillas.create!(account: account, version: 1, estado: 'retirada', marcadores: [])

    activar(version(1, 'borrador'))

    expect(ajena.reload.estado).to eq('retirada')
  end
end
