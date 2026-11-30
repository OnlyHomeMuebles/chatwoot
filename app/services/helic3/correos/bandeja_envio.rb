# frozen_string_literal: true

# COR-06 (T2): los correos al cliente salen por la bandeja de Google conectada
# en Chatwoot (Email - CRM, crm@onlyhome.co), no por el SMTP global. El
# parametro bandeja_correo dice cual: se busca en la cuenta el Channel::Email de
# Google con ese correo, sin ids en el codigo.
#
# Mismo mecanismo que ConversationReplyMailerHelper#base_smtp_settings (que no
# se toca): SMTP de Gmail con XOAUTH2 y el access token de la bandeja, renovado
# por Google::RefreshOauthTokenService si vencio. No crea Conversation ni Message.
class Helic3::Correos::BandejaEnvio
  # la bandeja no existe, no es de Google o perdio el token: nada puede salir.
  class NoConfigurada < StandardError; end

  SMTP_GMAIL = 'smtp.gmail.com'

  # lo que Gmail puede contestar al enviar (token rechazado, servidor ocupado,
  # timeout). ExceptionList::SMTP_EXCEPTIONS solo cubre SMTPSyntaxError.
  ERRORES_SMTP = [Net::SMTPError, Net::OpenTimeout, Net::ReadTimeout, SocketError,
                  Errno::ECONNREFUSED, Errno::ECONNRESET].freeze

  # canal listo para enviar; NoConfigurada si no hay bandeja de Google conectada con ese correo.
  def self.canal!(account)
    correo = Helic3::Catalogo::Parametro.find_by(account: account, clave: 'bandeja_correo')&.valor.to_s.strip.downcase
    canal = Channel::Email.where(account: account, provider: 'google').find_by('LOWER(email) = ?', correo) if correo.present?
    raise NoConfigurada, "sin bandeja de Google conectada para '#{correo}'" if canal&.provider_config&.dig('refresh_token').blank?

    canal
  end

  def self.smtp_settings(canal)
    {
      address: SMTP_GMAIL,
      port: 587,
      domain: SMTP_GMAIL,
      user_name: canal.imap_login.presence || canal.email,
      password: Google::RefreshOauthTokenService.new(channel: canal).access_token,
      authentication: 'xoauth2',
      enable_starttls_auto: true
    }
  rescue OAuth2::Error => e
    # Google revoco la autorizacion (invalid_grant): hay que reconectar la bandeja.
    raise NoConfigurada, e.message
  end
end
