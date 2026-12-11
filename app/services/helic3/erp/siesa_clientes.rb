# frozen_string_literal: true

# ERP-05: parser de la consulta de clientes de Siesa HUB, filtrada por cedula. Trae de CUALQUIER
# cliente (tenga compras o no): identificacion, nombre y contacto (telefono, correo, direccion).
# CIU-02: la ciudad viene como codigo DANE (idDepto + idCiudad), que se traduce a nombre contra el
# catalogo helic3_municipios. La consulta devuelve una fila por empresa del grupo (idCia 1..n),
# todas iguales para el tercero: se toma la primera.
module Helic3::Erp::SiesaClientes
  module_function

  # @return [Helic3::Erp::Customer, nil] nil si la cedula no esta en el maestro.
  def parsear(respuesta, cedula:)
    fila = filas(respuesta).first
    return nil if fila.nil?

    nombre = nombre_de(fila)
    return nil if nombre.blank?

    municipio = municipio_de(fila)
    Helic3::Erp::Customer.new(
      cedula: cedula, nombre: nombre,
      telefono: fila['telefono'].presence, email: fila['email'].presence,
      direccion: fila['direccion1'].presence,
      ciudad: municipio&.nombre, municipio_id: municipio&.id
    )
  end

  # CIU-02: traduce el codigo DANE de la fila a un municipio ACTIVO del catalogo. Nunca inventa:
  # si la fila trae un idPais distinto de Colombia (169), el codigo no esta en el catalogo o esta
  # desactivado, o no se puede armar, devuelve nil. (Si no viene idPais, se asume Colombia.)
  # @return [Helic3::Municipio, nil]
  def municipio_de(fila)
    return nil if fila['idPais'].present? && fila['idPais'].to_s.strip != '169'

    codigo = codigo_dane(fila)
    return nil if codigo.blank?

    municipio = Helic3::Municipio.activos.find_by(codigo_dane: codigo)
    Rails.logger.warn("[Helic3][CIU-02] codigo DANE #{codigo} sin municipio activo en el catalogo") if municipio.nil?
    municipio
  end

  # El codigo DANE es idDepto(2) + idCiudad(3) con ceros a la izquierda; si idCiudad ya trae los
  # 5 digitos (codigo completo), se usa tal cual.
  def codigo_dane(fila)
    ciudad = fila['idCiudad'].to_s.strip
    return ciudad if ciudad.length == 5

    depto = fila['idDepto'].to_s.strip
    return nil if depto.blank? || ciudad.blank?

    depto.rjust(2, '0') + ciudad.rjust(3, '0')
  end

  # Para una persona arma "Nombres Apellido1 Apellido2" (orden natural); para una empresa,
  # que no tiene nombres, usa la razon social tal cual.
  def nombre_de(fila)
    nombres = fila['nombres'].to_s.strip
    if nombres.present?
      [nombres, fila['apellido1'], fila['apellido2']]
        .map { |parte| parte.to_s.strip }.reject(&:blank?).join(' ')
    else
      fila['razonSocial'].to_s.strip.gsub(/\s+/, ' ')
    end
  end

  # Filas de detalle, o [] si no hay tabla (sin registros / payload de error), robusto a que
  # `detalle` venga como texto en vez de {Table:[...]}.
  def filas(respuesta)
    detalle = respuesta['detalle']
    tabla = detalle.is_a?(Hash) ? detalle['Table'] : nil
    tabla.is_a?(Array) ? tabla : []
  end
end
