# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Helic3 admin plantillas de correo (COR-04)', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agente) { create(:user, account: account, role: :agent) }
  let(:visita) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica', codigo: 'visita_tecnica',
                                              posicion: 0)
  end
  let(:plantilla) do
    Helic3::PlantillaCorreo.create!(account: account, proceso_garantia: visita, disparador: 'proceso_garantia',
                                    asunto: 'Tu PQR #{{RADICADO_PQR}}', cuerpo: 'Hola {{CLIENTE}}')
  end

  def url(sufijo)
    "/api/v1/accounts/#{account.id}/helic3/admin/plantillas_correo#{sufijo}"
  end

  describe 'GET index' do
    it 'lista las plantillas de la cuenta, con el nombre del proceso [admin]' do
      plantilla
      get url(''), headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      fila = response.parsed_body.first
      expect(fila).to include('disparador' => 'proceso_garantia', 'proceso_nombre' => 'Visita técnica')
    end

    it 'un agente no puede entrar (solo admin, a diferencia del catalogo generico)' do
      get url(''), headers: agente.create_new_auth_token

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'POST create' do
    it 'crea una plantilla para un disparador que todavia no tenia (p. ej. garantia_negada, D2)' do
      negada = Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Garantía negada',
                                                         codigo: 'garantia_negada', posicion: 1, es_terminal: true)

      post url(''), params: { plantilla_correo: { disparador: 'proceso_garantia', proceso_garantia_id: negada.id,
                                                  asunto: 'Tu PQR #{{RADICADO_PQR}} no procede',
                                                  cuerpo: 'Lo sentimos {{CLIENTE}}.' } },
                    headers: admin.create_new_auth_token

      expect(response).to have_http_status(:created)
    end

    it 'un marcador desconocido responde 422 con un mensaje legible, no 500' do
      post url(''), params: { plantilla_correo: { disparador: 'proceso_garantia', proceso_garantia_id: visita.id,
                                                  asunto: 'Hola {{CLIETNE}}', cuerpo: 'x' } },
                    headers: admin.create_new_auth_token

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('CLIETNE')
    end
  end

  describe 'PATCH update' do
    it 'Karen edita el asunto y el cuerpo' do
      patch url("/#{plantilla.id}"), params: { plantilla_correo: { asunto: 'Nuevo asunto' } },
                                     headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      expect(plantilla.reload.asunto).to eq('Nuevo asunto')
    end

    it 'apaga una plantilla (activo: false)' do
      patch url("/#{plantilla.id}"), params: { plantilla_correo: { activo: false } },
                                     headers: admin.create_new_auth_token

      expect(plantilla.reload.activo).to be(false)
    end

    # COR-07: Karen decide a que evento responde cada correo.
    it 'permite cambiar el proceso que dispara la plantilla' do
      otro = Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección', codigo: 'recoleccion',
                                                       posicion: 1)

      patch url("/#{plantilla.id}"), params: { plantilla_correo: { proceso_garantia_id: otro.id } },
                                     headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      expect(plantilla.reload.proceso_garantia_id).to eq(otro.id)
    end

    it 'pasar a cierre del caso limpia el proceso' do
      patch url("/#{plantilla.id}"), params: { plantilla_correo: { disparador: 'cierre_caso', proceso_garantia_id: visita.id } },
                                     headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(plantilla.reload).to have_attributes(disparador: 'cierre_caso', proceso_garantia_id: nil)
    end

    it 'no deja dos plantillas para el mismo proceso: 422 legible' do
      otro = Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección', codigo: 'recoleccion',
                                                       posicion: 1)
      Helic3::PlantillaCorreo.create!(account: account, proceso_garantia: otro, disparador: 'proceso_garantia',
                                      asunto: 'Recolección', cuerpo: 'Hola')

      patch url("/#{plantilla.id}"), params: { plantilla_correo: { proceso_garantia_id: otro.id } },
                                     headers: admin.create_new_auth_token

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('Ese disparador ya tiene un correo')
      expect(plantilla.reload.proceso_garantia_id).to eq(visita.id)
    end

    it 'no acepta un disparador que dev no envia (p. ej. pqr_radicada)' do
      patch url("/#{plantilla.id}"), params: { plantilla_correo: { disparador: 'pqr_radicada' } },
                                     headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(plantilla.reload.disparador).to eq('proceso_garantia')
    end
  end

  describe 'DELETE destroy' do
    it 'elimina la plantilla [admin]' do
      plantilla

      expect { delete url("/#{plantilla.id}"), headers: admin.create_new_auth_token }
        .to change(Helic3::PlantillaCorreo, :count).by(-1)
      expect(response).to have_http_status(:no_content)
    end

    it 'un agente no puede eliminar' do
      plantilla

      delete url("/#{plantilla.id}"), headers: agente.create_new_auth_token

      expect(response).to have_http_status(:unauthorized)
      expect(Helic3::PlantillaCorreo.exists?(plantilla.id)).to be(true)
    end
  end

  describe 'POST vista_previa' do
    it 'devuelve el asunto y el cuerpo con los datos de ejemplo, dentro del marco del correo (T7)' do
      post url("/#{plantilla.id}/vista_previa"), headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      body = response.parsed_body
      expect(body['asunto']).to include('1234') # RADICADO_PQR de ejemplo
      expect(body['cuerpo_html']).to include('Cliente de Ejemplo')
      expect(body['cuerpo_html']).to include('#F7F8FA').and include('/helic3/correo/logo.png')
    end

    # COR-07: lo que Karen esta editando y aun no guardo, ya con el Markdown convertido.
    it 'previsualiza el borrador sin guardarlo' do
      post url("/#{plantilla.id}/vista_previa"), params: { asunto: 'Borrador {{RADICADO_PQR}}', cuerpo: '*Hola* {{CLIENTE}}' },
                                                 headers: admin.create_new_auth_token, as: :json

      body = response.parsed_body
      expect(body['asunto']).to eq('Borrador 1234')
      expect(body['cuerpo_html']).to include('<em>Hola</em> Cliente de Ejemplo')
      expect(plantilla.reload.cuerpo).to eq('Hola {{CLIENTE}}')
    end
  end

  describe 'POST prueba' do
    before do
      Helic3::Catalogo::Parametro.create!(account: account, clave: 'bandeja_correo', valor: 'crm@onlyhome.co', unidad: 'texto')
      Helic3::Catalogo::Parametro.create!(account: account, clave: 'correo_remitente', valor: 'Only Home', unidad: 'texto')
      # el mailer pide delivery_method :smtp; se desvia a Mail::TestMailer para no abrir conexion.
      allow(Mail::SMTP).to receive(:new) { |settings| Mail::TestMailer.new(settings) }
      Mail::TestMailer.deliveries.clear
    end

    it 'envia la plantilla de ejemplo al administrador desde la bandeja crm@ (T2)' do
      create(:channel_email, account: account, email: 'crm@onlyhome.co', imap_login: 'crm@onlyhome.co', provider: 'google',
                             provider_config: { access_token: 'token', refresh_token: 'refresh', expires_on: 1.hour.from_now.utc.to_s })

      post url("/#{plantilla.id}/prueba"), headers: admin.create_new_auth_token

      expect(response).to have_http_status(:success)
      mail = Mail::TestMailer.deliveries.last
      expect(mail.to).to eq([admin.email])
      expect(mail[:from].value).to eq('Only Home <crm@onlyhome.co>')
      expect(mail.subject).to include('[PRUEBA]')
    end

    # COR-07: la prueba va al correo que elige el administrador.
    it 'envia la prueba al correo que elige el administrador' do
      create(:channel_email, account: account, email: 'crm@onlyhome.co', imap_login: 'crm@onlyhome.co', provider: 'google',
                             provider_config: { access_token: 'token', refresh_token: 'refresh', expires_on: 1.hour.from_now.utc.to_s })

      post url("/#{plantilla.id}/prueba"), params: { destinatario: 'karen@example.com' },
                                           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['destinatario']).to eq('karen@example.com')
      expect(Mail::TestMailer.deliveries.last.to).to eq(['karen@example.com'])
    end

    it 'rechaza un destinatario que no es un correo' do
      post url("/#{plantilla.id}/prueba"), params: { destinatario: 'no-es-correo' },
                                           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq(I18n.t('helic3.correos.destinatario_invalido'))
      expect(Mail::TestMailer.deliveries).to be_empty
    end

    it 'sin la bandeja conectada responde 422 con el motivo' do
      post url("/#{plantilla.id}/prueba"), headers: admin.create_new_auth_token

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq(I18n.t('helic3.correos.bandeja_no_configurada'))
      expect(Mail::TestMailer.deliveries).to be_empty
    end
  end
end
