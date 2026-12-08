# COR-04: Karen edita el asunto/cuerpo de cualquier plantilla de correo, la
# prende o la apaga, la ve tal como llega y se envia una prueba -- sin pedirle
# nada a desarrollo. Solo administradores, mismo criterio que
# Admin::CatalogosController (lectura y escritura aqui son ambas admin-only:
# a diferencia de un catalogo, el texto de un correo no lo necesita ver un
# agente para operar el expediente).
class Api::V1::Accounts::Helic3::Admin::PlantillasCorreoController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?
  before_action :set_registro, only: %i[update destroy vista_previa prueba]

  def index
    @registros = Helic3::PlantillaCorreo.where(account: Current.account)
                                        .includes(:proceso_garantia).order(:id)
  end

  # Para un disparador sin plantilla todavia (p. ej. garantia_negada, D2).
  def create
    @registro = Helic3::PlantillaCorreo.new(plantilla_params.merge(account: Current.account))
    @registro.save!
    render :show, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render_invalido(e.record)
  end

  # COR-07: el disparador (y su proceso) tambien se edita: Karen decide a que
  # evento responde cada correo. Un disparador ocupado responde 422 legible.
  def update
    @registro.update!(plantilla_params)
    render :show
  rescue ActiveRecord::RecordInvalid => e
    render_invalido(e.record)
  end

  # COR-07: un correo que ya no se quiere se borra (desactivarlo lo conserva).
  # La bitacora solo guarda el id de la plantilla, asi que no se pierde historia.
  def destroy
    @registro.destroy!
    head :no_content
  end

  # HTML tal como le llegaria al cliente, con los datos de ejemplo del
  # diccionario de marcadores (sin necesitar un caso real). COR-06 (T7): con el
  # mismo marco (layout) del correo real. COR-07: si llegan asunto/cuerpo, se
  # previsualiza ese borrador (lo que Karen esta editando y aun no guardo).
  def vista_previa
    cuerpo_html = Helic3::Correos::Renderizar.cuerpo_html(params[:cuerpo].presence || @registro.cuerpo, datos_de_ejemplo)
    render json: {
      asunto: Helic3::Correos::Renderizar.asunto(params[:asunto].presence || @registro.asunto, datos_de_ejemplo),
      cuerpo_html: ApplicationController.render(
        template: 'helic3/notificaciones_mailer/correo_proceso', layout: 'layouts/helic3/notificaciones',
        assigns: Helic3::NotificacionesMailer.marco(Current.account).merge(cuerpo_html: cuerpo_html)
      )
    }
  end

  # COR-06 (T2): la prueba sale por la misma bandeja conectada que los correos
  # reales (crm@onlyhome.co). Funciona aunque correos_cliente_activos este
  # apagado. COR-07: al correo que el administrador elija (por defecto, el suyo).
  def prueba
    destinatario = params[:destinatario].presence || Current.user.email
    unless destinatario.match?(URI::MailTo::EMAIL_REGEXP)
      return render json: { error: I18n.t('helic3.correos.destinatario_invalido') }, status: :unprocessable_entity
    end

    Helic3::NotificacionesMailer.with(account: Current.account)
                                .correo_proceso(
                                  destinatario: destinatario,
                                  asunto: "[PRUEBA] #{Helic3::Correos::Renderizar.asunto(@registro.asunto, datos_de_ejemplo)}",
                                  cuerpo_html: Helic3::Correos::Renderizar.cuerpo_html(@registro.cuerpo, datos_de_ejemplo)
                                ).deliver_now
    render json: { destinatario: destinatario }
  rescue Helic3::Correos::BandejaEnvio::NoConfigurada
    render json: { error: I18n.t('helic3.correos.bandeja_no_configurada') }, status: :unprocessable_entity
  rescue *Helic3::Correos::BandejaEnvio::ERRORES_SMTP => e
    render json: { error: I18n.t('helic3.correos.smtp_error', detalle: e.message) }, status: :unprocessable_entity
  end

  private

  def datos_de_ejemplo
    Helic3::Formatos::DatosDelFormato::DATOS_DE_EJEMPLO
  end

  def set_registro
    @registro = Helic3::PlantillaCorreo.find_by!(account: Current.account, id: params[:id])
  end

  # COR-07: al pasar de un proceso al cierre del caso, el proceso anterior no
  # debe quedar colgado (el check constraint lo exige).
  def plantilla_params
    atributos = params.require(:plantilla_correo).permit(:asunto, :cuerpo, :activo, :disparador, :proceso_garantia_id)
    atributos[:proceso_garantia_id] = nil if atributos[:disparador] == 'cierre_caso'
    atributos
  end

  # Un marcador desconocido ({{CLIETNE}}) es el error esperable aqui: se
  # traduce a 422 con el mensaje de la validacion, no a un 500.
  def render_invalido(record)
    render json: { error: record.errors.full_messages.join(', ') }, status: :unprocessable_entity
  end
end
