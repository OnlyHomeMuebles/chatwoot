# frozen_string_literal: true

# CIU-04: la ciudad del caso se deriva del municipio del catálogo DANE; no se teclea a mano
# (CA#1). Dado el bloque de campos, reemplaza/agrega `ciudad` con el nombre oficial del
# municipio elegido en el selector. Si no se eligió municipio, deja los campos como están.
# Toda la validación del id (existe y está activo) vive en Helic3::Municipios::Resolver.ciudad_de.
module Helic3::CiudadDerivada
  extend ActiveSupport::Concern

  private

  def con_ciudad_del_municipio(campos)
    ciudad = Helic3::Municipios::Resolver.ciudad_de(campos[:municipio_id])
    ciudad ? campos.merge(ciudad: ciudad) : campos
  end
end
