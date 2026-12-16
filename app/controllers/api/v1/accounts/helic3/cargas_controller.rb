# IND-03 (parcial): "Carga de Datos", solo para administradores (criterio del
# Dash CX: "un agente no ve la pestaña Carga de Datos"). IND-27: facturas y
# devoluciones; cada tipo tiene su importador (Helic3::Carga.importador).
class Api::V1::Accounts::Helic3::CargasController < Api::V1::Accounts::BaseController
  before_action :check_admin_authorization?

  def index
    @cargas = Helic3::Carga.where(account: Current.account).includes(:usuario).order(created_at: :desc)
  end

  # IND-20: el .xlsx se pasa a CSV aqui (una sola vez) y ese CSV queda como
  # archivo de la carga; el job no vuelve a llamar a LibreOffice.
  def create
    error = error_de_archivo
    return render_error(error) if error
    return render_modo_invalido unless Helic3::Carga::MODOS.include?(params[:modo])
    return render_error('anio invalido o faltante') if params[:tipo] == 'devoluciones' && anio.nil?

    contenido = importador.verificar_columnas!(params[:archivo])
    @carga = crear_carga_y_encolar(contenido)
    render :show
  rescue Helic3::Cargas::ImportarFacturas::ColumnasFaltantes => e
    render_error(e.message)
  rescue Helic3::Formatos::Conversor::Error, CSV::MalformedCSVError
    render_archivo_ilegible
  end

  # IND-20: antes de procesar, la pantalla muestra cuantos registros trae el
  # archivo y que columnas faltan (como el Dash CX). No guarda nada.
  def validar
    error = error_de_archivo
    return render_error(error) if error

    render json: importador.validar(params[:archivo])
  rescue Helic3::Formatos::Conversor::Error, CSV::MalformedCSVError
    render_archivo_ilegible
  end

  # Borra el registro del historial de la carga. Las facturas que ya haya
  # insertado NO se borran con ella (dependent: :restrict_with_error en el
  # modelo) -- son datos reales del negocio, no se van solo porque se limpie
  # el historial de "quien subio que". Por eso esto solo libera cargas vacias
  # (0 insertadas/actualizadas: un intento fallido, de prueba, o rechazado).
  def destroy
    carga = Helic3::Carga.find_by(account: Current.account, id: params[:id])
    return render_carga_no_encontrada if carga.nil?
    return render_carga_procesando if carga.estado == 'procesando'
    return render_carga_con_registros(carga) unless carga.destroy

    head :no_content
  end

  private

  def error_de_archivo
    return 'tipo de carga no soportado todavia' unless Helic3::Carga::TIPOS.include?(params[:tipo])
    return 'falta el archivo' if params[:archivo].blank?

    'formato no soportado: sube un archivo .xlsx, .csv o .txt' unless
      Helic3::Cargas::ImportarFacturas.extension_permitida?(params[:archivo].original_filename)
  end

  def importador
    Helic3::Carga.importador(params[:tipo])
  end

  # IND-27: el Excel de devoluciones no trae año; lo elige quien carga.
  def anio
    numero = Integer(params[:anio], exception: false)
    numero if numero&.between?(2000, Date.current.year + 1)
  end

  def crear_carga_y_encolar(contenido)
    nombre_archivo = params[:archivo].original_filename
    carga = Helic3::Carga.create!(
      account: Current.account, tipo: params[:tipo], modo: params[:modo], usuario: Current.user,
      nombre_archivo: nombre_archivo, estado: 'procesando', anio: (anio if params[:tipo] == 'devoluciones')
    )
    carga.archivo.attach(io: StringIO.new(contenido), filename: "#{File.basename(nombre_archivo, '.*')}.csv",
                         content_type: 'text/csv')
    Helic3::ImportarFacturasJob.perform_later(carga_id: carga.id)
    carga
  end

  def render_error(mensaje)
    render json: { error: mensaje }, status: :unprocessable_entity
  end

  def render_archivo_ilegible
    render_error('no se pudo leer el archivo; revisa que no este danado')
  end

  def render_modo_invalido
    render json: { error: 'modo invalido o faltante' }, status: :unprocessable_entity
  end

  def render_carga_no_encontrada
    render json: { error: 'carga no encontrada' }, status: :not_found
  end

  def render_carga_procesando
    render json: { error: 'la carga todavia se esta procesando, espera a que termine' }, status: :unprocessable_entity
  end

  # "facturas"/"devoluciones": el tipo ya es el plural de lo que inserta.
  def render_carga_con_registros(carga)
    render json: { error: "esta carga ya tiene #{carga.tipo} insertadas; no se puede borrar del historial" },
           status: :unprocessable_entity
  end
end
