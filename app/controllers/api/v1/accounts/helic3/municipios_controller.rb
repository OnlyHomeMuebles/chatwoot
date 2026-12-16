class Api::V1::Accounts::Helic3::MunicipiosController < Api::V1::Accounts::BaseController
  # CIU-04: catálogo DANE de solo lectura para poblar el selector dependiente
  # departamento -> municipio del formulario de PQR (y la búsqueda directa de
  # municipio). Es global (no por cuenta): el mismo catálogo para todas. Solo las
  # filas activas, ordenadas por nombre; el front filtra municipios por departamento.
  def index
    @departamentos = Helic3::Departamento.activos.order(:nombre)
    @municipios = Helic3::Municipio.activos.order(:nombre)
  end
end
