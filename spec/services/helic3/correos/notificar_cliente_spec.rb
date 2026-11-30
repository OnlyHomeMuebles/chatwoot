# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Correos::NotificarCliente do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:garantia) { Helic3::Garantia.create!(account: account, ticket: ticket) }
  let(:visita) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica', codigo: 'visita_tecnica', posicion: 0)
  end
  let(:recoleccion) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección', codigo: 'recoleccion', posicion: 1)
  end
  let(:entrega) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Entrega de producto', codigo: 'entrega_producto',
                                              posicion: 2, es_terminal: true)
  end
  let(:negada) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Garantía negada', codigo: 'garantia_negada',
                                              posicion: 3, es_terminal: true)
  end
  let(:item) { garantia.items.create!(account: account, producto_nombre: 'Sofá', proceso: visita) }
  let!(:plantilla_visita) do
    Helic3::PlantillaCorreo.create!(account: account, proceso_garantia: visita, disparador: 'proceso_garantia',
                                    asunto: 'Tu PQR #{{RADICADO_PQR}} avanza a Visita Técnica',
                                    cuerpo: 'Hola {{CLIENTE}}, avanza a **Visita Técnica**.')
  end
  # token vigente: Google::RefreshOauthTokenService lo usa sin renovarlo.
  let!(:canal) do
    create(:channel_email, account: account, email: 'crm@onlyhome.co', imap_login: 'crm@onlyhome.co', provider: 'google',
                           provider_config: { access_token: 'token-vigente', refresh_token: 'refresh',
                                              expires_on: 1.hour.from_now.utc.to_s })
  end

  def registrar(tipo, payload = {}, garantia: nil)
    Helic3::Evento.registrar!(ticket: ticket, tipo: tipo, origen: 'humano', garantia: garantia, payload: payload)
  end

  def evento_de_proceso(proceso = visita, item_id: item.id)
    registrar('proceso_avanzado', { 'item_id' => item_id, 'proceso_id' => proceso.id }, garantia: garantia)
  end

  def motivo_no_enviado
    Helic3::Evento.find_by!(ticket: ticket, tipo: 'correo_no_enviado').payload['motivo']
  end

  before do
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'bandeja_correo', valor: 'crm@onlyhome.co', unidad: 'texto')
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'correo_remitente', valor: 'Only Home', unidad: 'texto')
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'correos_cliente_activos', valor: 'true', unidad: 'booleano')
    Helic3::TicketDato.create!(account: account, ticket: ticket, cliente_nombre: 'Ana', cliente_email: 'ana@example.com')
    Helic3::PlantillaCorreo.create!(account: account, disparador: 'cierre_caso',
                                    asunto: 'Finalizamos tu PQR #{{RADICADO_PQR}}', cuerpo: '¡Felicidades, {{CLIENTE}}!')
    # el mailer pide delivery_method :smtp; se desvia a Mail::TestMailer para no
    # abrir conexion y poder leer el correo enviado.
    allow(Mail::SMTP).to receive(:new) { |settings| Mail::TestMailer.new(settings) }
    Mail::TestMailer.deliveries.clear
  end

  describe 'proceso_avanzado' do
    it 'envia la plantilla del proceso nuevo con los datos del producto y lo deja en la bitacora' do
      evento = evento_de_proceso

      described_class.call(evento: evento)

      mail = Mail::TestMailer.deliveries.last
      expect(mail.to).to eq(['ana@example.com'])
      expect(mail.subject).to eq("Tu PQR ##{ticket.display_id} avanza a Visita Técnica")
      expect(mail.body.to_s).to include('Hola Ana').and include('<strong>Visita Técnica</strong>')
      enviado = Helic3::Evento.find_by!(ticket: ticket, tipo: 'correo_enviado')
      expect(enviado.payload).to include('destinatario' => 'ana@example.com', 'plantilla_id' => plantilla_visita.id,
                                         'evento_origen_id' => evento.id)
    end

    it 'sale desde la bandeja crm@ con el nombre de correo_remitente, por SMTP de Gmail con XOAUTH2' do
      described_class.call(evento: evento_de_proceso)

      mail = Mail::TestMailer.deliveries.last
      expect(mail[:from].value).to eq('Only Home <crm@onlyhome.co>')
      expect(mail.delivery_method.settings).to include(address: 'smtp.gmail.com', port: 587, user_name: 'crm@onlyhome.co',
                                                       password: 'token-vigente', authentication: 'xoauth2')
    end

    it 'no crea conversaciones ni mensajes en Chatwoot' do
      evento = evento_de_proceso

      expect { described_class.call(evento: evento) }.not_to change(Message, :count)
      expect(Conversation.where(inbox: canal.inbox)).to be_empty
    end

    it 'sin plantilla activa para el proceso, no envia ni registra nada' do
      plantilla_visita.update!(activo: false)

      described_class.call(evento: evento_de_proceso)

      expect(Mail::TestMailer.deliveries).to be_empty
      expect(Helic3::Evento.where(ticket: ticket).pluck(:tipo)).to eq(['proceso_avanzado'])
    end

    it 'un proceso que Karen crea despues, con plantilla activa, tambien envia (sin tocar codigo)' do
      nuevo = Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Tapizado', codigo: 'tapizado', posicion: 9)
      Helic3::PlantillaCorreo.create!(account: account, proceso_garantia: nuevo, disparador: 'proceso_garantia',
                                      asunto: 'Tu producto pasa a tapizado', cuerpo: 'Hola {{CLIENTE}}')

      described_class.call(evento: evento_de_proceso(nuevo))

      expect(Mail::TestMailer.deliveries.map(&:subject)).to eq(['Tu producto pasa a tapizado'])
    end

    it 'si el item del evento ya no existe, no hace nada' do
      expect { described_class.call(evento: evento_de_proceso(item_id: -1)) }.not_to raise_error
      expect(Mail::TestMailer.deliveries).to be_empty
    end

    it 'es idempotente: un reintento no reenvia el mismo correo del mismo evento' do
      evento = evento_de_proceso
      described_class.call(evento: evento)

      expect { described_class.call(evento: evento) }.not_to change(Mail::TestMailer.deliveries, :size)
    end

    it 'un intento previo fallido (correo_no_enviado) SI se reintenta' do
      ticket.datos.update!(cliente_email: nil)
      evento = evento_de_proceso
      described_class.call(evento: evento)

      ticket.datos.update!(cliente_email: 'ana@example.com')
      described_class.call(evento: evento)

      expect(Mail::TestMailer.deliveries.size).to eq(1)
    end
  end

  describe 'garantia_abierta' do
    before do
      Helic3::PlantillaCorreo.create!(account: account, proceso_garantia: recoleccion, disparador: 'proceso_garantia',
                                      asunto: 'Tu PQR avanza a Recolección', cuerpo: 'Hola {{CLIENTE}}')
    end

    def evento_de_apertura(items)
      iniciales = items.map { |i| { 'item_id' => i.id, 'proceso_id' => i.proceso_id } }
      registrar('garantia_abierta', { 'garantia_id' => garantia.id, 'procesos_iniciales' => iniciales }, garantia: garantia)
    end

    it 'dos productos en el mismo proceso inicial: un solo correo, sin «Finalizamos tu PQR»' do
      sillas = Array.new(2) { garantia.items.create!(account: account, producto_nombre: 'Silla', proceso: recoleccion) }

      described_class.call(evento: evento_de_apertura(sillas))

      expect(Mail::TestMailer.deliveries.map(&:subject)).to eq(['Tu PQR avanza a Recolección'])
    end

    it 'productos en procesos iniciales distintos: un correo por proceso' do
      silla = garantia.items.create!(account: account, producto_nombre: 'Silla', proceso: recoleccion)

      described_class.call(evento: evento_de_apertura([item, silla]))

      expect(Mail::TestMailer.deliveries.size).to eq(2)
    end

    it 'usa el proceso con el que nacio el producto aunque ya se haya movido' do
      evento = evento_de_apertura([item])
      item.update!(proceso: recoleccion)

      described_class.call(evento: evento)

      expect(Mail::TestMailer.deliveries.map(&:subject)).to eq(["Tu PQR ##{ticket.display_id} avanza a Visita Técnica"])
    end
  end

  describe 'cierre de la PQR sin garantia' do
    let(:solucionado) do
      Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Solucionado', codigo: 'solucionado', detiene_reloj: true)
    end
    let(:en_gestion) { Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'En gestión', codigo: 'en_gestion') }

    it 'respondida envia «Finalizamos tu PQR» con los datos del expediente' do
      described_class.call(evento: registrar('respondida'))

      mail = Mail::TestMailer.deliveries.last
      expect(mail.subject).to eq("Finalizamos tu PQR ##{ticket.display_id}")
      expect(mail.body.to_s).to include('¡Felicidades, Ana!')
    end

    it 'respondida con garantia abierta no envia el cierre (para el cliente el caso sigue)' do
      garantia

      described_class.call(evento: registrar('respondida'))

      expect(Mail::TestMailer.deliveries).to be_empty
      expect(Helic3::Evento.where(ticket: ticket, tipo: 'correo_no_enviado')).to be_empty
    end

    it 'etapa_cambiada a la etapa final envia el cierre; a otra etapa, nada' do
      described_class.call(evento: registrar('etapa_cambiada', { 'etapa_id' => en_gestion.id }))
      expect(Mail::TestMailer.deliveries).to be_empty

      described_class.call(evento: registrar('etapa_cambiada', { 'etapa_id' => solucionado.id }))
      expect(Mail::TestMailer.deliveries.map(&:subject)).to eq(["Finalizamos tu PQR ##{ticket.display_id}"])
    end

    it '«Finalizamos tu PQR» sale una sola vez por caso, aunque llegue por otro evento' do
      described_class.call(evento: registrar('respondida'))
      described_class.call(evento: registrar('etapa_cambiada', { 'etapa_id' => solucionado.id }))

      expect(Mail::TestMailer.deliveries.size).to eq(1)
    end
  end

  describe 'garantia_finalizada' do
    def evento_de_cierre
      registrar('garantia_finalizada', { 'observacion' => 'Entregado' }, garantia: garantia)
    end

    it 'envia «Finalizamos tu PQR» con el radicado de la PQR' do
      garantia.items.create!(account: account, producto_nombre: 'Sofá', proceso: entrega)

      described_class.call(evento: evento_de_cierre)

      expect(Mail::TestMailer.deliveries.map(&:subject)).to eq(["Finalizamos tu PQR ##{ticket.display_id}"])
    end

    it 'si algun producto termino en garantia negada, no envia y registra garantia_negada' do
      garantia.items.create!(account: account, producto_nombre: 'Sofá', proceso: entrega)
      garantia.items.create!(account: account, producto_nombre: 'Silla', proceso: negada)

      described_class.call(evento: evento_de_cierre)

      expect(Mail::TestMailer.deliveries).to be_empty
      expect(motivo_no_enviado).to eq('garantia_negada')
    end

    it 'editar la observacion despues (nuevo garantia_finalizada) no reenvia el cierre' do
      garantia.items.create!(account: account, producto_nombre: 'Sofá', proceso: entrega)
      described_class.call(evento: evento_de_cierre)

      described_class.call(evento: evento_de_cierre)

      expect(Mail::TestMailer.deliveries.size).to eq(1)
    end
  end

  describe 'motivos de no envio' do
    it 'sin correo del cliente: sin_correo' do
      ticket.datos.update!(cliente_email: 'no-es-un-correo')

      described_class.call(evento: evento_de_proceso)

      expect(motivo_no_enviado).to eq('sin_correo')
    end

    it 'con correos_cliente_activos en false: correos_desactivados' do
      Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'correos_cliente_activos').update!(valor: 'false')

      described_class.call(evento: evento_de_proceso)

      expect(Mail::TestMailer.deliveries).to be_empty
      expect(motivo_no_enviado).to eq('correos_desactivados')
    end

    it 'si bandeja_correo no es una bandeja de Google conectada: bandeja_no_configurada' do
      Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'bandeja_correo').update!(valor: 'otra@onlyhome.co')

      described_class.call(evento: evento_de_proceso)

      expect(Mail::TestMailer.deliveries).to be_empty
      expect(motivo_no_enviado).to eq('bandeja_no_configurada')
    end

    it 'si Google revoco la autorizacion al renovar el token: bandeja_no_configurada, sin excepcion' do
      servicio_token = instance_double(Google::RefreshOauthTokenService)
      allow(Google::RefreshOauthTokenService).to receive(:new).and_return(servicio_token)
      respuesta = OAuth2::Response.new(Faraday::Response.new(status: 400, response_body: '{"error":"invalid_grant"}',
                                                             response_headers: { 'Content-Type' => 'application/json' }))
      allow(servicio_token).to receive(:access_token).and_raise(OAuth2::Error.new(respuesta))

      expect { described_class.call(evento: evento_de_proceso) }.not_to raise_error
      expect(motivo_no_enviado).to eq('bandeja_no_configurada')
    end

    it 'si Gmail rechaza el envio: smtp_error, sin excepcion' do
      allow(Mail::SMTP).to receive(:new).and_raise(Net::SMTPAuthenticationError, '535 token rechazado')

      expect { described_class.call(evento: evento_de_proceso) }.not_to raise_error
      expect(motivo_no_enviado).to eq('smtp_error')
    end
  end

  it 'con correo_destino_pruebas, el correo va a esa direccion y la bitacora guarda el destinatario original' do
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'correo_destino_pruebas', valor: 'qa@onlyhome.co', unidad: 'texto')

    described_class.call(evento: evento_de_proceso)

    expect(Mail::TestMailer.deliveries.last.to).to eq(['qa@onlyhome.co'])
    enviado = Helic3::Evento.find_by!(ticket: ticket, tipo: 'correo_enviado')
    expect(enviado.payload).to include('destinatario' => 'qa@onlyhome.co', 'destinatario_original' => 'ana@example.com')
  end
end
