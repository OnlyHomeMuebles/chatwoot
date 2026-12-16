# frozen_string_literal: true

# CIU-03 (Pieza 5): pantalla de normalizacion de ciudades en Super Admin. Hereda de
# SuperAdmin::ApplicationController (ya exige super admin). index analiza en vivo (solo lee:
# es la simulacion) y muestra el form con una fila por valor distinto; create aplica las
# decisiones en Sidekiq; show enseña el resultado; revertir deshace. Una sola corrida en curso
# por cuenta. Mismo patron que MIG-02.
class Helic3::SuperAdmin::NormalizacionesController < SuperAdmin::ApplicationController
  before_action :set_cuenta, only: %i[index create]
  before_action :set_corrida, only: %i[show revertir]
  before_action :exigir_ninguna_en_curso, only: %i[create revertir]

  def index
    @filas = Helic3::Normalizacion::Analizador.analizar(@cuenta)
    @municipios = Helic3::Municipio.activos.includes(:departamento).order(:nombre)
    # Etiqueta "Nombre (Departamento)" por id, armada aqui una sola vez. Las filas automaticas
    # la usan sin tocar fila.municipio.departamento (los municipios del indice no lo traen cargado,
    # seria un N+1), y la vista arma el catalogo clonable a partir de @municipios.
    @etiqueta_municipio = @municipios.to_h { |m| [m.id, "#{m.nombre} (#{m.departamento.nombre})"] }
    @corridas = Helic3::Normalizacion::Corrida.where(account: @cuenta).order(created_at: :desc)
    @en_curso = @corridas.en_curso.exists?
  end

  def show; end

  # Crea la corrida y lanza el trabajo. La corrida nace aqui para poder redirigir a show.
  def create
    corrida = Helic3::Normalizacion::Corrida.create!(account: @cuenta, estado: 'aplicando',
                                                     creada_por: current_super_admin)
    Helic3::NormalizarCiudadesJob.perform_later(corrida, decisiones_param)
    redirect_to helic3_admin_normalizacione_path(corrida)
  end

  def revertir
    return volver('Solo se puede revertir una corrida completada.') unless @corrida.estado == 'completada'

    @corrida.update!(estado: 'revirtiendo')
    Helic3::RevertirNormalizacionJob.perform_later(@corrida)
    redirect_to helic3_admin_normalizacione_path(@corrida)
  end

  private

  # Ver MigracionesController: forzamos el namespace a :super_admin para que el menu de
  # administrate no trate esta pagina como un recurso suyo.
  def namespace
    :super_admin
  end

  def set_cuenta
    @cuentas = Account.order(:name)
    @cuenta = params[:account_id].present? ? Account.find(params[:account_id]) : @cuentas.first
  end

  def set_corrida
    @corrida = Helic3::Normalizacion::Corrida.find(params[:id])
    @cuenta = @corrida.account
  end

  def exigir_ninguna_en_curso
    return unless Helic3::Normalizacion::Corrida.where(account: @cuenta).en_curso.exists?

    volver('Ya hay una normalización en curso en esta cuenta. Espera a que termine.')
  end

  def volver(alerta)
    destino = if @corrida
                helic3_admin_normalizacione_path(@corrida)
              else
                helic3_admin_normalizaciones_path(account_id: @cuenta.id)
              end
    redirect_to destino, alert: alerta
  end

  # El form manda decisiones[0][valor]=... decisiones[0][municipio_id]=...; las volvemos
  # { "valor" => "municipio_id" }. Sin municipio ("") el Aplicador deja la ficha como esta.
  def decisiones_param
    params.to_unsafe_h.fetch(:decisiones, {}).values.to_h { |d| [d[:valor], d[:municipio_id].presence] }
  end
end
