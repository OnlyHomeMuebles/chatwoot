# frozen_string_literal: true

require 'rails_helper'

# CIU-03: aplica las decisiones (valor -> municipio_id) de la pantalla: reescribe ciudad con el
# nombre oficial, llena municipio_id, guarda el alias y registra cada ficha tocada para revertir.
RSpec.describe Helic3::Normalizacion::Aplicador do
  let(:account) { create(:account) }

  let!(:bogota) do
    bogota_dc = Helic3::Departamento.create!(codigo_dane: '11', nombre: 'Bogotá, D.C.')
    Helic3::Municipio.create!(codigo_dane: '11001', nombre: 'Bogotá, D.C.', departamento: bogota_dc)
  end

  def ficha(ciudad)
    ticket = create(:ticket, account: account)
    Helic3::TicketDato.create!(account: account, ticket: ticket, ciudad: ciudad, fuentes: {}, productos: [])
  end

  def nueva_corrida
    Helic3::Normalizacion::Corrida.create!(account: account, estado: 'aplicando')
  end

  it 'reescribe ciudad con el nombre oficial, llena municipio_id y registra el cambio' do
    f1 = ficha('BOGOTA')
    f2 = ficha('bogota dc')

    corrida = described_class.aplicar(nueva_corrida, { 'BOGOTA' => bogota.id, 'bogota dc' => bogota.id })

    expect(f1.reload).to have_attributes(ciudad: 'Bogotá, D.C.', municipio_id: bogota.id)
    expect(f2.reload).to have_attributes(ciudad: 'Bogotá, D.C.', municipio_id: bogota.id)
    expect(corrida.estado).to eq('completada')
    expect(corrida.cambios.count).to eq(2)
    expect(corrida.cambios.find_by(ticket_dato: f1).ciudad_anterior).to eq('BOGOTA')
  end

  it 'guarda el alias para que la proxima vez el valor sea automatico' do
    ficha('BOGOTA')

    described_class.aplicar(nueva_corrida, { 'BOGOTA' => bogota.id })

    expect(Helic3::Municipios::Resolver.emparejar('BOGOTA').estado).to eq(:automatico)
    expect(Helic3::MunicipioAlias.find_by(alias_normalizado: 'bogota')&.municipio).to eq(bogota)
  end

  it 'no toca las fichas de un valor sin asignar (municipio_id en blanco)' do
    f = ficha('Barrio xyz 123')

    corrida = described_class.aplicar(nueva_corrida, { 'Barrio xyz 123' => nil })

    expect(f.reload).to have_attributes(ciudad: 'Barrio xyz 123', municipio_id: nil)
    expect(corrida.cambios.count).to eq(0)
  end

  # CA#6: correr la normalizacion dos veces no cambia nada la segunda vez.
  it 'es idempotente: la segunda corrida no vuelve a tocar las fichas ya normalizadas' do
    ficha('BOGOTA')
    described_class.aplicar(nueva_corrida, { 'BOGOTA' => bogota.id })

    corrida2 = described_class.aplicar(nueva_corrida, { 'Bogotá, D.C.' => bogota.id })

    expect(corrida2.cambios.count).to eq(0)
  end

  it 'cuenta en el resumen los valores asignados y los que quedaron sin asignar' do
    ficha('BOGOTA')

    corrida = described_class.aplicar(nueva_corrida, { 'BOGOTA' => bogota.id, 'Barrio xyz 123' => nil })

    expect(corrida.conteos).to include('valores_asignados' => 1, 'valores_sin_asignar' => 1)
  end

  # Jhan (bloqueante 3): un cambio administrativo no debe mover updated_at, o MIG-02 creería que el
  # caso se editó tras migrar y se negaría a revertirlo.
  it 'no mueve el updated_at de la ficha al aplicar' do
    f = ficha('BOGOTA')

    expect { described_class.aplicar(nueva_corrida, { 'BOGOTA' => bogota.id }) }
      .not_to(change { f.reload.updated_at })
  end

  # Jhan (bloqueante 2): borrar una ficha con un cambio registrado no debe fallar por la FK.
  it 'deja destruir una ficha que ya tiene un cambio registrado (on_delete: cascade)' do
    f = ficha('BOGOTA')
    described_class.aplicar(nueva_corrida, { 'BOGOTA' => bogota.id })

    expect { f.reload.destroy! }.not_to raise_error
  end
end
