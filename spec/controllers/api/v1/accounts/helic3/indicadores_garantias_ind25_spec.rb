# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 Indicadores de Garantias por motivo y detalle (IND-25)', type: :request do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:calidad) { Helic3::Catalogo::MotivoGarantia.create!(account: account, nombre: 'Calidad', codigo: 'calidad') }

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    { Time.zone.local(2026, 1, 10, 12, 0) => [calidad, calidad, nil], Time.zone.local(2026, 7, 10, 12, 0) => [calidad] }
      .each do |abierta_at, motivos|
        garantia = Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: abierta_at)
        motivos.each do |motivo|
          Helic3::GarantiaItem.create!(account: account, garantia: garantia, producto_nombre: 'Sofá', motivo_garantia: motivo)
        end
      end
  end

  def csv(seccion)
    get "/api/v1/accounts/#{account.id}/helic3/indicadores/garantias/csv", params: { seccion: seccion },
                                                                           headers: agent.create_new_auth_token
    CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';')
  end

  it 'el CSV de motivos trae solo los trimestres con datos y la fila Total, que suma los productos' do
    expect(csv('motivo_por_trimestre')).to eq([%w[Motivo T1 T3 Total], %w[Calidad 2 1 3], ['Sin motivo', '1', '0', '1'],
                                               %w[Total 3 1 4]])
  end

  it 'el CSV de detalle trae la fila Total aunque ningun producto tenga detalle' do
    expect(csv('detalle_por_trimestre')).to eq([%w[Detalle T1 T3 Total], ['Sin detalle', '3', '1', '4'], %w[Total 3 1 4]])
  end
end
