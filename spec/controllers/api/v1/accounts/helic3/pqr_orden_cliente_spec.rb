require 'rails_helper'

# BAN-12: el nombre del cliente sale de la ficha del caso (ERP o migracion); si
# falta, del contacto de la conversacion; si tambien falta, del titulo. Mostrar y
# ordenar usan ese mismo orden.
RSpec.describe 'Helic3 Bandeja de PQR: nombre y orden por cliente (BAN-12)', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:motivo) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def radicar(titulo, cliente_nombre, conversation_id: nil)
    ticket = Helic3::Casos::Radicar.new(account: account, titulo: titulo, motivo_pqr: motivo, origen: :humano,
                                        conversation_id: conversation_id).call
    Helic3::TicketDato.find_or_initialize_by(ticket: ticket).update!(account: account, cliente_nombre: cliente_nombre)
    ticket
  end

  def get_pqr(query = {})
    get "/api/v1/accounts/#{account.id}/helic3/pqr", params: query, headers: agent.create_new_auth_token
  end

  def nombres
    response.parsed_body['payload'].map { |fila| fila.dig('cliente', 'nombre') }
  end

  it 'sort=cliente ordena por el nombre de la ficha, no por el titulo' do
    radicar('Garantía #1159 – Zoila', 'Zoila')
    radicar('Garantía #1160 – Ana', 'Ana')
    radicar('Garantía #1161 – Bruno', 'Bruno')

    get_pqr(sort: 'cliente', direction: 'asc')
    expect(nombres).to eq(%w[Ana Bruno Zoila])

    get_pqr(sort: 'cliente', direction: 'desc')
    expect(nombres).to eq(%w[Zoila Bruno Ana])
  end

  it 'con la ficha vacia, el nombre y el orden salen del contacto de la conversacion' do
    contacto = create(:contact, account: account, name: 'Carlos')
    conversacion = create(:conversation, account: account, contact: contacto)
    radicar('Garantía #1162', ' ', conversation_id: conversacion.id)
    radicar('Garantía #1163', 'Bruno')
    radicar('Garantía #1164', 'Daniela')

    get_pqr(sort: 'cliente', direction: 'asc')

    expect(nombres).to eq(%w[Bruno Carlos Daniela])
  end

  it 'GET helic3/pqr devuelve el nombre de la ficha aunque haya contacto' do
    contacto = create(:contact, account: account, name: 'Contacto WhatsApp')
    conversacion = create(:conversation, account: account, contact: contacto)
    radicar('Garantía #1165', 'ANDRES BARELA', conversation_id: conversacion.id)

    get_pqr

    expect(nombres).to eq(['ANDRES BARELA'])
  end
end
