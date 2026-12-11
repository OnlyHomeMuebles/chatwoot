# frozen_string_literal: true

# CIU-01: administracion del catalogo DANE de municipios en Super Admin. Hereda de
# SuperAdmin::ApplicationController (ya exige super admin), igual que MIG-02. No hay
# accion de eliminar: un municipio no se borra, se desactiva (toggle), porque los
# casos que ya lo tienen deben seguir mostrandolo.
class Helic3::SuperAdmin::MunicipiosController < SuperAdmin::ApplicationController
  before_action :cargar_departamentos, only: %i[index new create edit update]
  before_action :set_municipio, only: %i[edit update toggle]

  def index
    @municipios = Helic3::Municipio.includes(:departamento).order(:nombre)
    @municipios = @municipios.where(departamento_id: params[:departamento_id]) if params[:departamento_id].present?
    if params[:q].present?
      termino = "%#{params[:q].strip}%"
      @municipios = @municipios.where('helic3_municipios.nombre ILIKE :t OR helic3_municipios.codigo_dane ILIKE :t', t: termino)
    end
    @municipios = @municipios.page(params[:page]).per(50)
  end

  def new
    @municipio = Helic3::Municipio.new
  end

  def edit; end

  def create
    @municipio = Helic3::Municipio.new(municipio_params)
    return render(:new, status: :unprocessable_entity) unless @municipio.save

    redirect_to helic3_admin_municipios_path
  end

  def update
    return render(:edit, status: :unprocessable_entity) unless @municipio.update(municipio_params)

    redirect_to helic3_admin_municipios_path(filtros)
  end

  def toggle
    @municipio.update!(activo: !@municipio.activo)
    redirect_to helic3_admin_municipios_path(filtros)
  end

  private

  # Administrate deriva el namespace del nombre de la clase; lo forzamos al real
  # para que el menu lateral se dibuje normal (mismo motivo que MIG-02).
  def namespace
    :super_admin
  end

  def set_municipio
    @municipio = Helic3::Municipio.find(params[:id])
  end

  def cargar_departamentos
    @departamentos = Helic3::Departamento.order(:nombre)
  end

  def municipio_params
    params.require(:municipio).permit(:codigo_dane, :nombre, :departamento_id, :activo)
  end

  # Conserva busqueda y filtro al volver a la lista tras editar o activar/desactivar.
  def filtros
    params.permit(:q, :departamento_id, :page).to_h.compact_blank
  end
end
