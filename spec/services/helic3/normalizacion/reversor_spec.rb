# frozen_string_literal: true

require 'rails_helper'

# CIU-03: revierte una corrida. Devuelve ciudad al valor que tenia y deja municipio_id en null.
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

  it 'devuelve ciudad a su valor anterior y deja municipio_id en null (CA#5)' do
    f = ficha('BOGOTA')
    corrida = Helic3::Normalizacion::Aplicador.aplicar(account, { 'BOGOTA' => bogota.id })
    expect(f.reload).to have_attributes(ciudad: 'Bogotá, D.C.', municipio_id: bogota.id)

    described_class.revertir(corrida)

    expect(f.reload).to have_attributes(ciudad: 'BOGOTA', municipio_id: nil)
    expect(corrida.reload.estado).to eq('revertida')
  end

  it 'no borra los alias aprendidos' do
    ficha('BOGOTA')
    corrida = Helic3::Normalizacion::Aplicador.aplicar(account, { 'BOGOTA' => bogota.id })

    described_class.revertir(corrida)

    expect(Helic3::MunicipioAlias.find_by(alias_normalizado: 'bogota')&.municipio).to eq(bogota)
  end
end
