# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Catalogo::SeederService do
  it 'IND-26: siembra la Peticion como el tipo de Derechos de Peticion, y solo esa' do
    account = create(:account)

    described_class.new(account).sembrar!

    expect(Helic3::Catalogo::Tipo.where(account: account, derecho_peticion: true).pluck(:codigo)).to eq(['peticion'])
  end
end
