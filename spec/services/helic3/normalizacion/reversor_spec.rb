# frozen_string_literal: true

require 'rails_helper'

# CIU-03: revierte una corrida. Devuelve ciudad y municipio_id al valor que tenía la ficha.
# No borra los alias aprendidos (esos se quedan). CA#5.
RSpec.describe Helic3::Normalizacion::Reversor do
  let(:account) { create(:account) }

  let!(:bogota) do
    bogota_dc = Helic3::Departamento.create!(codigo_dane: '11', nombre: 'Bogotá, D.C.')
    Helic3::Municipio.create!(codigo_dane: '11001', nombre: 'Bogotá, D.C.', departamento: bogota_dc)
  end

  def ficha(ciudad)
    ticket = create(:ticket, account: account)
    Helic3::TicketDato.create!(account: account, ticket: ticket, ciudad: ciudad, fuentes: {}, productos: [])
  end

  def aplicar(decisiones)
    corrida = Helic3::Normalizacion::Corrida.create!(account: account, estado: 'aplicando')
    Helic3::Normalizacion::Aplicador.aplicar(corrida, decisiones)
  end

  it 'devuelve ciudad a su valor anterior y deja municipio_id en null (CA#5)' do
    f = ficha('BOGOTA')
    corrida = aplicar({ 'BOGOTA' => bogota.id })
    expect(f.reload).to have_attributes(ciudad: 'Bogotá, D.C.', municipio_id: bogota.id)

    described_class.revertir(corrida)

    expect(f.reload).to have_attributes(ciudad: 'BOGOTA', municipio_id: nil)
    expect(corrida.reload.estado).to eq('revertida')
  end

  it 'restaura el municipio anterior si la ficha ya tenía uno (CA#5)' do
    antioquia = Helic3::Departamento.create!(codigo_dane: '05', nombre: 'Antioquia')
    medellin = Helic3::Municipio.create!(codigo_dane: '05001', nombre: 'Medellín', departamento: antioquia)
    f = ficha('Bogotá, D.C.')
    f.update!(municipio: bogota)

    corrida = aplicar({ 'Bogotá, D.C.' => medellin.id })
    expect(f.reload).to have_attributes(ciudad: 'Medellín', municipio_id: medellin.id)

    described_class.revertir(corrida)

    expect(f.reload).to have_attributes(ciudad: 'Bogotá, D.C.', municipio_id: bogota.id)
  end

  it 'no borra los alias aprendidos' do
    ficha('BOGOTA')
    corrida = aplicar({ 'BOGOTA' => bogota.id })

    described_class.revertir(corrida)

    expect(Helic3::MunicipioAlias.find_by(alias_normalizado: 'bogota')&.municipio).to eq(bogota)
  end

  # Jhan (bloqueante 3): revertir tampoco debe mover updated_at de la ficha.
  it 'no mueve el updated_at de la ficha al revertir' do
    f = ficha('BOGOTA')
    corrida = aplicar({ 'BOGOTA' => bogota.id })

    expect { described_class.revertir(corrida) }.not_to(change { f.reload.updated_at })
  end

  # Jhan: si revertir falla, el rollback deja los datos normalizados, así que la corrida vuelve a
  # 'completada' con el error (reintentable) en vez de quedar 'fallida'.
  it 'si el revertir falla, la corrida queda completada con el mensaje de error' do
    ficha('BOGOTA')
    corrida = aplicar({ 'BOGOTA' => bogota.id })
    # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Helic3::TicketDato).to receive(:update_columns).and_raise(StandardError, 'boom')
    # rubocop:enable RSpec/AnyInstance

    described_class.revertir(corrida)

    expect(corrida.reload).to have_attributes(estado: 'completada', mensaje_error: 'boom')
  end
end
