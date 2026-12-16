# frozen_string_literal: true

require 'rails_helper'

# CIU-03: agrupa los valores distintos de ciudad de las fichas de una cuenta y propone, por cada
# uno, el municipio y el estado (automatico / ambiguo / sin_coincidencia). Solo lee: no toca nada.
RSpec.describe Helic3::Normalizacion::Analizador do
  before do
    Helic3::MunicipioAlias.delete_all
    Helic3::Municipio.delete_all
    Helic3::Departamento.delete_all
    valle = Helic3::Departamento.create!(codigo_dane: '76', nombre: 'Valle del Cauca')
    narino = Helic3::Departamento.create!(codigo_dane: '52', nombre: 'Nariño')
    Helic3::Municipio.create!(codigo_dane: '76400', nombre: 'La Unión', departamento: valle)
    Helic3::Municipio.create!(codigo_dane: '52399', nombre: 'La Unión', departamento: narino)
  end

  let(:account) { create(:account) }
  let!(:bogota) do
    bogota_dc = Helic3::Departamento.create!(codigo_dane: '11', nombre: 'Bogotá, D.C.')
    Helic3::Municipio.create!(codigo_dane: '11001', nombre: 'Bogotá, D.C.', departamento: bogota_dc)
  end

  def ficha(ciudad, cuenta = account)
    ticket = create(:ticket, account: cuenta)
    Helic3::TicketDato.create!(account: cuenta, ticket: ticket, ciudad: ciudad, fuentes: {}, productos: [])
  end

  it 'agrupa los valores distintos, cuenta casos y propone municipio + estado' do
    3.times { ficha('BOGOTA') }
    2.times { ficha('bogota dc') }
    ficha('La Union')
    ficha('Barrio xyz 123')

    por_valor = described_class.analizar(account).index_by(&:valor)

    expect(por_valor['BOGOTA']).to have_attributes(num_casos: 3, municipio: bogota, estado: :automatico)
    expect(por_valor['bogota dc']).to have_attributes(num_casos: 2, municipio: bogota, estado: :automatico)
    expect(por_valor['La Union']).to have_attributes(num_casos: 1, municipio: nil, estado: :ambiguo)
    expect(por_valor['Barrio xyz 123']).to have_attributes(num_casos: 1, municipio: nil, estado: :sin_coincidencia)
  end

  it 'ignora las fichas sin ciudad (nil o vacia)' do
    ficha(nil)
    ficha('')
    ficha('BOGOTA')

    expect(described_class.analizar(account).map(&:valor)).to contain_exactly('BOGOTA')
  end

  it 'solo cuenta las fichas de la cuenta dada' do
    ficha('BOGOTA', create(:account))
    ficha('BOGOTA', account)

    expect(described_class.analizar(account).sole.num_casos).to eq(1)
  end

  # CA#3: la simulación (analizar) no toca ninguna fila.
  it 'no modifica las fichas: solo lee' do
    f = ficha('BOGOTA')

    expect { described_class.analizar(account) }
      .not_to(change { [f.reload.ciudad, f.reload.municipio_id] })
  end

  # Jhan: una ciudad ya normalizada (nombre oficial + municipio en TODAS sus fichas) no debe
  # reaparecer como pendiente.
  it 'excluye los valores ya normalizados del todo' do
    ya = ficha('Bogotá, D.C.')
    ya.update_columns(municipio_id: bogota.id)
    ficha('BOGOTA') # esta sí sigue pendiente (texto sin normalizar)

    expect(described_class.analizar(account).map(&:valor)).to contain_exactly('BOGOTA')
  end

  it 'mantiene pendiente un valor normalizado a medias (alguna ficha sin municipio)' do
    normalizada = ficha('Bogotá, D.C.')
    normalizada.update_columns(municipio_id: bogota.id)
    ficha('Bogotá, D.C.') # misma etiqueta, pero sin municipio

    fila = described_class.analizar(account).find { |f| f.valor == 'Bogotá, D.C.' }
    expect(fila.num_casos).to eq(2)
  end

  # Jhan (rendimiento): el analisis arma el catalogo UNA sola vez y lo reutiliza, aunque haya
  # muchos valores distintos (antes recargaba los ~1.122 municipios por cada valor).
  it 'carga el catalogo de municipios una sola vez aunque haya varios valores distintos' do
    ficha('BOGOTA')
    ficha('La Union')
    ficha('Cali')
    ficha('Barrio xyz 123')

    expect(Helic3::Municipio).to receive(:activos).once.and_call_original

    described_class.analizar(account)
  end
end
