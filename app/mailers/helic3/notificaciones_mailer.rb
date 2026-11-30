# frozen_string_literal: true

# COR-02 / COR-06: el correo informativo que recibe el cliente cuando cambia el
# estado de su caso. Layout propio (app/views/layouts/helic3/), NO el de
# Chatwoot (mailer/base.liquid via EmailTemplate.resolver) -- el contenido ya
# viene renderizado a HTML seguro por Helic3::Correos::Renderizar.
#
# COR-06 (T2): sale por la bandeja de Google conectada
# (Helic3::Correos::BandejaEnvio), no por el SMTP global. La direccion del
# remitente es siempre la del canal (Gmail reescribe cualquier otra);
# correo_remitente es solo el nombre visible: "Only Home <crm@onlyhome.co>".
class Helic3::NotificacionesMailer < ApplicationMailer
  layout 'layouts/helic3/notificaciones'

  # ApplicationMailer traga las excepciones SMTP (solo deja un log): aqui el
  # llamador SI necesita enterarse de la falla para registrar
  # correo_no_enviado en la bitacora, asi que se relanza.
  rescue_from(*ExceptionList::SMTP_EXCEPTIONS) { |exception| raise exception }

  REDES = %w[facebook instagram tiktok].freeze
  CARPETA_IMAGENES = 'helic3/correo'

  # COR-06 (T7): las variables del marco (layout) para una cuenta. Las usa este
  # mailer y la vista previa de Catalogos, para que se vean igual.
  def self.marco(account)
    valor = ->(clave) { Helic3::Catalogo::Parametro.find_by(account: account, clave: clave)&.valor }
    {
      firma: valor.call('correo_firma'),
      sitio_web: valor.call('correo_sitio_web'),
      logo_url: valor.call('correo_logo_url') || imagen_publica('logo.png'),
      redes: REDES.filter_map do |red|
        url = valor.call("correo_url_#{red}")
        { nombre: red.capitalize, url: url, icono_url: imagen_publica("#{red}.png") } if url.present?
      end
    }
  end

  # URL absoluta (Gmail no resuelve rutas relativas) de un PNG en public/helic3/correo.
  def self.imagen_publica(archivo)
    "#{ENV.fetch('FRONTEND_URL', '')}/#{CARPETA_IMAGENES}/#{archivo}"
  end

  def correo_proceso(destinatario:, asunto:, cuerpo_html:)
    canal = Helic3::Correos::BandejaEnvio.canal!(params[:account])

    @cuerpo_html = cuerpo_html
    self.class.marco(params[:account]).each { |nombre, valor| instance_variable_set("@#{nombre}", valor) }

    mail(to: destinatario, subject: asunto,
         from: email_address_with_name(canal.email, remitente),
         delivery_method: :smtp,
         delivery_method_options: Helic3::Correos::BandejaEnvio.smtp_settings(canal))
  end

  private

  def remitente
    Helic3::Catalogo::Parametro.find_by(account: params[:account], clave: 'correo_remitente')&.valor
  end
end
