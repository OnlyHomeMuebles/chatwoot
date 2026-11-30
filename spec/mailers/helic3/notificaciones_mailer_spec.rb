# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::NotificacionesMailer do
  let(:account) { create(:account) }

  def parametro(clave, valor, unidad: 'texto')
    Helic3::Catalogo::Parametro.create!(account: account, clave: clave, valor: valor, unidad: unidad)
  end

  def correo
    described_class.with(account: account).correo_proceso(destinatario: 'ana@example.com', asunto: 'Asunto',
                                                          cuerpo_html: '<p>Hola Ana</p>')
  end

  context 'with the crm@ inbox connected' do
    before do
      create(:channel_email, account: account, email: 'crm@onlyhome.co', imap_login: 'crm@onlyhome.co', provider: 'google',
                             provider_config: { access_token: 'token-vigente', refresh_token: 'refresh',
                                                expires_on: 1.hour.from_now.utc.to_s })
      parametro('bandeja_correo', 'CRM@onlyhome.co')
      parametro('correo_remitente', 'Only Home')
    end

    it 'sale como "Only Home <crm@onlyhome.co>" por SMTP de Gmail con XOAUTH2' do
      mail = correo.message

      expect(mail[:from].value).to eq('Only Home <crm@onlyhome.co>')
      expect(mail.delivery_method).to be_a(Mail::SMTP)
      expect(mail.delivery_method.settings).to include(address: 'smtp.gmail.com', port: 587, user_name: 'crm@onlyhome.co',
                                                       password: 'token-vigente', authentication: 'xoauth2',
                                                       enable_starttls_auto: true)
    end

    it 'arma el marco de Karen: logo, firma con negrita, redes solo con URL y sitio web' do
      parametro('correo_firma', "Atentamente,\nDepartamento de Experiencia al Cliente - Only Home")
      parametro('correo_sitio_web', 'https://www.onlymuebles.com')
      parametro('correo_url_instagram', 'https://instagram.com/onlyhome')

      html = correo.message.body.to_s

      expect(html).to include('<p>Hola Ana</p>', '#F7F8FA', '/helic3/correo/logo.png', 'instagram.png')
      expect(html).to include('<strong>Departamento de Experiencia al Cliente - Only Home</strong>')
      expect(html).to include('www.onlymuebles.com')
      expect(html).not_to include('facebook.png', 'tiktok.png', '<svg', 'base64')
    end

    it 'correo_logo_url tiene prioridad sobre el logo de public/' do
      parametro('correo_logo_url', 'https://cdn.onlyhome.co/logo.png')

      expect(correo.message.body.to_s).to include('https://cdn.onlyhome.co/logo.png')
    end
  end

  it 'sin bandeja de Google conectada para bandeja_correo levanta NoConfigurada' do
    parametro('bandeja_correo', 'crm@onlyhome.co')

    expect { correo.message }.to raise_error(Helic3::Correos::BandejaEnvio::NoConfigurada)
  end
end
