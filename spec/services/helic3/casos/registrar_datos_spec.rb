# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Casos::RegistrarDatos do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }

  def registrar(campos, fuente)
    described_class.new(ticket: ticket, campos: campos, fuente: fuente).call
  end

  it 'crea la ficha 1:1 y guarda el valor con su fuente' do
    datos = registrar({ direccion: 'Calle 1' }, :ia)

    expect(datos.direccion).to eq('Calle 1')
    expect(datos.fuentes['direccion']).to eq('ia')
    expect(ticket.reload.datos).to eq(datos)
  end

  it 'no crea una segunda ficha al registrar dos veces' do
    registrar({ direccion: 'A' }, :ia)
    registrar({ ciudad: 'Armenia' }, :ia)

    expect(Helic3::TicketDato.where(ticket: ticket).count).to eq(1)
  end

  it 'un campo vacio no borra el valor que ya habia' do
    registrar({ direccion: 'Calle 1' }, :humano)
    registrar({ direccion: '' }, :humano)

    expect(ticket.reload.datos.direccion).to eq('Calle 1')
  end

  it 'guarda el detalle tipificado por id' do
    detalle = Helic3::Catalogo::DetalleTipificado.create!(account: account, nombre: 'Tela motosa',
                                                          codigo: 'tela_motosa')
    datos = registrar({ detalle_tipificado_id: detalle.id }, :ia)

    expect(datos.detalle_tipificado).to eq(detalle)
    expect(datos.fuentes['detalle_tipificado_id']).to eq('ia')
  end

  # CIU-04: el municipio del catálogo DANE respalda la ciudad; se guarda por id, con fuente.
  it 'guarda el municipio del catálogo DANE por id' do
    departamento = Helic3::Departamento.create!(codigo_dane: '63', nombre: 'Quindío')
    municipio = Helic3::Municipio.create!(codigo_dane: '63001', nombre: 'Armenia', departamento: departamento)
    datos = registrar({ municipio_id: municipio.id }, :humano)

    expect(datos.municipio).to eq(municipio)
    expect(datos.fuentes['municipio_id']).to eq('humano')
  end

  describe 'precedencia humano > confirmado > erp > ia' do
    {
      %w[ia erp] => true,
      %w[ia humano] => true,
      %w[erp humano] => true,
      %w[erp ia] => false,
      %w[humano erp] => false,
      %w[humano ia] => false,
      # H3A-17: el dato confirmado por el cliente le gana al ERP y a la deduccion ia,
      # pero no a la correccion de una persona.
      %w[erp confirmado] => true,
      %w[ia confirmado] => true,
      %w[confirmado humano] => true,
      %w[confirmado erp] => false,
      %w[confirmado ia] => false,
      %w[humano confirmado] => false
    }.each do |(previa, nueva), pisa|
      it "#{nueva} #{pisa ? 'pisa' : 'NO pisa'} a #{previa}" do
        registrar({ direccion: 'vieja' }, previa.to_sym)
        registrar({ direccion: 'nueva' }, nueva.to_sym)

        expect(ticket.reload.datos.direccion).to eq(pisa ? 'nueva' : 'vieja')
        expect(ticket.datos.fuentes['direccion']).to eq(pisa ? nueva : previa)
      end
    end
  end
end
