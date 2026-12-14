# frozen_string_literal: true

require 'csv'

# CIU-01: siembra el catalogo DANE desde el CSV oficial de la DIVIPOLA
# (db/data/helic3/divipola.csv). Idempotente (regla de Julian desde SIE-01):
# solo crea los codigos que no existen, nunca modifica ni reactiva uno que ya
# existe, para que las ediciones de Super Admin sobrevivan a otra siembra.
# Se siembran todos los lugares con codigo DANE (municipios, areas no
# municipalizadas e isla): un cliente puede vivir en cualquiera.
module Helic3::Municipios::SeederDivipola
  RUTA_CSV = Rails.root.join('db/data/helic3/divipola.csv')

  def self.sembrar!(ruta = RUTA_CSV)
    CSV.foreach(ruta, headers: true, encoding: 'bom|utf-8') do |fila|
      depto = Helic3::Departamento.find_or_create_by!(codigo_dane: fila['Código Departamento']) do |d|
        d.nombre = Helic3::Municipios::NombreLegible.call(fila['Nombre Departamento'])
      end
      Helic3::Municipio.find_or_create_by!(codigo_dane: fila['Código Municipio']) do |m|
        m.departamento = depto
        m.nombre = Helic3::Municipios::NombreLegible.call(fila['Nombre Municipio'])
      end
    end
  end
end
