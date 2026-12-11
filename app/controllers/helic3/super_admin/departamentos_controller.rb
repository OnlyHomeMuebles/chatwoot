# frozen_string_literal: true

# CIU-01: administracion del catalogo DANE de departamentos en Super Admin.
# Igual que municipios: sin eliminar (se desactiva, no se borra).
class Helic3::SuperAdmin::DepartamentosController < SuperAdmin::ApplicationController
  before_action :set_departamento, only: %i[edit update toggle]

  def index
    @departamentos = Helic3::Departamento.order(:nombre)
    if params[:q].present?
      termino = "%#{params[:q].strip}%"
      @departamentos = @departamentos.where('nombre ILIKE :t OR codigo_dane ILIKE :t', t: termino)
    end
    @departamentos = @departamentos.page(params[:page]).per(50)
  end

  def new
    @departamento = Helic3::Departamento.new
  end

  def edit; end

  def create
    @departamento = Helic3::Departamento.new(departamento_params)
    return render(:new, status: :unprocessable_entity) unless @departamento.save

    redirect_to helic3_admin_departamentos_path
  end

  def update
    return render(:edit, status: :unprocessable_entity) unless @departamento.update(departamento_params)

    redirect_to helic3_admin_departamentos_path(filtros)
  end

  def toggle
    @departamento.update!(activo: !@departamento.activo)
    redirect_to helic3_admin_departamentos_path(filtros)
  end

  private

  def namespace
    :super_admin
  end

  def set_departamento
    @departamento = Helic3::Departamento.find(params[:id])
  end

  def departamento_params
    params.require(:departamento).permit(:codigo_dane, :nombre, :activo)
  end

  def filtros
    params.permit(:q, :page).to_h.compact_blank
  end
end
