# frozen_string_literal: true

# CIU-03: normaliza un texto de ciudad (minusculas, sin tildes, sin puntuacion ni adornos de
# capital) y lo empareja con un municipio del catalogo. Un alias guardado gana; si no, el nombre
# debe resolver a un unico municipio ACTIVO, o queda ambiguo (existe en varios departamentos) o
# sin coincidencia. Nunca adivina: ante duda, no asigna municipio.
module Helic3::Municipios::Resolver
  module_function

  # Un emparejamiento: el municipio (o nil) y por que (automatico / ambiguo / sin_coincidencia).
  Resultado = Data.define(:municipio, :estado)

  # Catalogo precomputado para emparejar muchos textos sin recargarlo cada vez:
  #   aliases    => { alias_normalizado => MunicipioAlias } (con su municipio ya cargado)
  #   por_nombre => { nombre_normalizado => [Municipio activos] }
  Indice = Data.define(:aliases, :por_nombre)

  # Arma el indice con solo dos consultas. Un analisis de muchas ciudades lo construye una vez
  # (via Analizador) y lo reutiliza; sin el, cada emparejar arma el suyo (igual que antes).
  def construir_indice
    Indice.new(
      aliases: Helic3::MunicipioAlias.includes(:municipio).index_by(&:alias_normalizado),
      por_nombre: Helic3::Municipio.activos.group_by { |m| normalizar(m.nombre) }
    )
  end

  # "d c", "d t" y "distrito capital" (ya sin puntuacion): adornos que no distinguen municipio.
  ADORNOS = /\b(d\s*c|d\s*t|distrito\s+capital)\b/

  # Forma canonica para comparar: "Bogotá, D.C." y "BOGOTA DC" caen ambas en "bogota".
  def normalizar(texto)
    base = I18n.transliterate(texto.to_s.downcase)   # sin tildes, minusculas
    base = base.gsub(/[^a-z0-9\s]/, ' ').squish       # sin puntuacion; colapsa espacios
    base.gsub(ADORNOS, ' ').squish                    # quita los adornos de capital
  end

  # @param indice [Indice] opcional; sin el se arma uno solo para esta llamada.
  # @return [Resultado]
  def emparejar(texto, indice = construir_indice)
    norm = normalizar(texto)
    return Resultado.new(nil, :sin_coincidencia) if norm.blank?

    alias_m = indice.aliases[norm]
    return Resultado.new(alias_m.municipio, :automatico) if alias_m

    candidatos = indice.por_nombre.fetch(norm, [])
    case candidatos.size
    when 1 then Resultado.new(candidatos.first, :automatico)
    when 0 then Resultado.new(nil, :sin_coincidencia)
    else Resultado.new(nil, :ambiguo)
    end
  end
end
