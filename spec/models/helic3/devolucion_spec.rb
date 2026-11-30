# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Devolucion, type: :model do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }

  # Revision de Jhan (PR #149): presupuesto_dias_habiles tenia que salir de
  # plazo_total_garantia (el mismo presupuesto de Garantia, reusado, como ya
  # documentaba el comentario de la clase) -- antes leia
  # 'plazo_total_devolucion', que nadie siembra, asi que quedaba en nil.
  it 'copia el presupuesto de dias del mismo parametro de Garantia al crear' do
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'plazo_total_garantia',
                                        valor: '30', unidad: 'dias_habiles')

    devolucion = described_class.create!(account: account, ticket: ticket)

    expect(devolucion.presupuesto_dias_habiles).to eq(30)
  end

  it 'congela el reloj del presupuesto cuando la devolución ya está cerrada' do
    parametros = Helic3::ParametrosGarantia.new(total_dias: 30, umbral_verde: 15, umbral_amarillo: 5)
    devolucion = described_class.create!(account: account, ticket: ticket)
    devolucion.update!(abierta_at: Time.utc(2026, 2, 2, 15), cerrada_at: Time.utc(2026, 2, 11, 15))

    consumidos = devolucion.presupuesto(parametros: parametros).consumidos

    calendario = Helic3::CalendarioHabil.new
    expect(consumidos).to eq(calendario.dias_habiles_entre(Date.new(2026, 2, 2), Date.new(2026, 2, 11)))
    expect(consumidos).to be < calendario.dias_habiles_entre(Date.new(2026, 2, 2), Helic3::CalendarioHabil.hoy)
  end
end
