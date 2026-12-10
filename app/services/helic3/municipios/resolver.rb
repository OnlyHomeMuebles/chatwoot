# frozen_string_literal: true

# CIU-03: normaliza un texto de ciudad (minusculas, sin tildes, sin puntuacion ni adornos de
# capital) y lo empareja con un municipio del catalogo. Un alias guardado gana; si no, el nombre
# debe resolver a un unico municipio ACTIVO, o queda ambiguo (existe en varios departamentos) o
# sin coincidencia. Nunca adivina: ante duda, no asigna municipio.
module Helic3::Municipios::Resolver
  module_function

  # Un emparejamiento: el municipio (o nil) y por que (automatico / ambiguo / sin_coincidencia).
  Resultado = Data.define(:municipio, :estado)

  # "d c", "d t" y "distrito capital" (ya sin puntuacion): adornos que no distinguen municipio.
  ADORNOS = /\b(d\s*c|d\s*t|distrito\s+capital)\b/

  # Forma canonica para comparar: "Bogotá, D.C." y "BOGOTA DC" caen ambas en "bogota".
  def normalizar(texto)
    base = I18n.transliterate(texto.to_s.downcase)   # sin tildes, minusculas
    base = base.gsub(/[^a-z0-9\s]/, ' ').squish       # sin puntuacion; colapsa espacios
    base.gsub(ADORNOS, ' ').squish                    # quita los adornos de capital
  end

  # @return [Resultado]
  def emparejar(texto)
    norm = normalizar(texto)
    return Resultado.new(nil, :sin_coincidencia) if norm.blank?

    alias_m = Helic3::MunicipioAlias.find_by(alias_normalizado: norm)
    return Resultado.new(alias_m.municipio, :automatico) if alias_m

    candidatos = Helic3::Municipio.activos.select { |m| normalizar(m.nombre) == norm }
    case candidatos.size
    when 1 then Resultado.new(candidatos.first, :automatico)
    when 0 then Resultado.new(nil, :sin_coincidencia)
    else Resultado.new(nil, :ambiguo)
    end
  end
end
