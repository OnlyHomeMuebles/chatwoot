# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::NotificarClienteJob do
  let(:ticket) { create(:ticket) }

  it 'delega el evento en Helic3::Correos::NotificarCliente' do
    evento = Helic3::Evento.registrar!(ticket: ticket, tipo: 'respondida', origen: :humano)
    allow(Helic3::Correos::NotificarCliente).to receive(:call)

    described_class.perform_now(evento.id)

    expect(Helic3::Correos::NotificarCliente).to have_received(:call).with(evento: evento)
  end

  it 'si el evento ya no existe, no hace nada' do
    allow(Helic3::Correos::NotificarCliente).to receive(:call)

    described_class.perform_now(-1)

    expect(Helic3::Correos::NotificarCliente).not_to have_received(:call)
  end
end
