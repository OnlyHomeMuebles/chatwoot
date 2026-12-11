# frozen_string_literal: true

require 'rails_helper'

# IND-29: "Detalle de clientes y casos" de Garantías.
RSpec.describe Helic3::Indicadores::GarantiasCasos do
  let(:account) { create(:account) }
  let(:en_curso) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica', codigo: 'visita', posicion: 1)
  end
  let(:terminal) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Entrega de producto', codigo: 'entrega', posicion: 9,
                                              es_terminal: true)
  end

  around { |ejemplo| travel_to(Time.zone.local(2026, 12, 10, 12, 0)) { ejemplo.run } }

  before do
    { 'plazo_total_garantia' => '30', 'umbral_verde_garantia' => '15', 'umbral_amarillo_garantia' => '5' }.each do |clave, valor|
      Helic3::Catalogo::Parametro.create!(account: account, clave: clave, valor: valor, unidad: 'dias_habiles')
    end
  end

  def crear_garantia(abierta_at:, proceso:, cerrada_at: nil, ticket: create(:ticket, account: account))
    garantia = Helic3::Garantia.create!(account: account, ticket: ticket, abierta_at: abierta_at, cerrada_at: cerrada_at)
    Helic3::GarantiaItem.create!(account: account, garantia: garantia, producto_nombre: 'Cama', proceso: proceso)
    garantia
  end

  def listar(pagina: 1)
    described_class.new(account: account, garantias_filtradas: Helic3::Garantia.where(account: account)).listar(pagina: pagina)
  end

  it 'el nombre y la tienda salen de la ficha, y el caso migrado sin conversación también abre su expediente' do
    migrado = Helic3::Ticket.create!(account: account, title: 'Migrado')
    Helic3::TicketDato.create!(account: account, ticket: migrado, cliente_nombre: 'Ana Pérez', centro_operacion_nombre: 'OM CALI SUR')
    crear_garantia(abierta_at: 3.days.ago, proceso: en_curso, ticket: migrado)

    fila = listar[:casos].sole

    expect(fila).to include(ticket_id: migrado.id, cliente: 'Ana Pérez', centro_operacion: 'OM CALI SUR')
    expect(fila).not_to have_key(:conversation_display_id)
  end

  it 'sin nombre en la ficha usa el del contacto de la conversación' do
    conversacion = create(:conversation, account: account)
    ticket = create(:ticket, account: account, conversation: conversacion)
    crear_garantia(abierta_at: 3.days.ago, proceso: en_curso, ticket: ticket)

    expect(listar[:casos].sole[:cliente]).to eq(conversacion.contact.name)
  end

  it 'las cerradas van al final por id y la página las trae como solucionadas' do
    cerrada_antigua = crear_garantia(abierta_at: 90.days.ago, proceso: terminal, cerrada_at: 1.day.ago)
    abierta = crear_garantia(abierta_at: 2.days.ago, proceso: en_curso)
    cerrada_reciente = crear_garantia(abierta_at: 5.days.ago, proceso: terminal, cerrada_at: 1.day.ago)

    resultado = listar

    expect(resultado[:casos].map { |fila| fila[:id] }).to eq([abierta.id, cerrada_antigua.id, cerrada_reciente.id])
    expect(resultado[:casos].drop(1).map { |fila| fila[:etapa] }).to all(eq('solucionada'))
  end
end
