# frozen_string_literal: true

# CIU-03: agrupa los valores distintos de ciudad de las fichas de una cuenta y propone, por cada
# uno, el municipio y el estado (via Resolver). Solo lee: es la simulacion de la pantalla, no toca
# ninguna fila. La pantalla deja ajustar a mano las propuestas antes de aplicar.
module Helic3::Normalizacion::Analizador
  module_function

  # Una fila de la tabla de analisis: el texto tal cual, cuantas fichas lo tienen, y la propuesta.
  Fila = Data.define(:valor, :num_casos, :municipio, :estado)

  def analizar(account)
    # El catalogo se arma una sola vez y se reutiliza para todos los valores (antes se recargaba
    # por cada uno). Agrupamos por (ciudad, municipio_id) para saber, por cada valor, con que
    # municipios quedaron sus fichas; asi excluimos las ya normalizadas y no reaparecen como pendientes.
    indice = Helic3::Municipios::Resolver.construir_indice
    Helic3::TicketDato.where(account: account)
                      .where.not(ciudad: [nil, ''])
                      .group(:ciudad, :municipio_id).count
                      .each_with_object({}) { |((valor, mid), n), h| (h[valor] ||= {})[mid] = n }
                      .filter_map { |valor, por_municipio| fila_si_pendiente(valor, por_municipio, indice) }
  end

  # La Fila a normalizar, o nil si ese valor ya quedo normalizado: todas sus fichas con el municipio
  # propuesto y con el nombre oficial, de modo que aplicar no cambiaria nada (no tiene sentido re-ofrecerlo).
  def fila_si_pendiente(valor, por_municipio, indice)
    resultado = Helic3::Municipios::Resolver.emparejar(valor, indice)
    ya_normalizado = resultado.municipio.present? &&
                     valor == resultado.municipio.nombre &&
                     por_municipio.keys == [resultado.municipio.id]
    return if ya_normalizado

    Fila.new(valor, por_municipio.values.sum, resultado.municipio, resultado.estado)
  end
end
