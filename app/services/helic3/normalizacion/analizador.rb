# frozen_string_literal: true

# CIU-03: agrupa los valores distintos de ciudad de las fichas de una cuenta y propone, por cada
# uno, el municipio y el estado (via Resolver). Solo lee: es la simulacion de la pantalla, no toca
# ninguna fila. La pantalla deja ajustar a mano las propuestas antes de aplicar.
module Helic3::Normalizacion::Analizador
  module_function

  # Una fila de la tabla de analisis: el texto tal cual, cuantas fichas lo tienen, y la propuesta.
  Fila = Data.define(:valor, :num_casos, :municipio, :estado)

  def analizar(account)
    Helic3::TicketDato.where(account: account)
                      .where.not(ciudad: [nil, ''])
                      .group(:ciudad).count
                      .map do |valor, num_casos|
      resultado = Helic3::Municipios::Resolver.emparejar(valor)
      Fila.new(valor, num_casos, resultado.municipio, resultado.estado)
    end
  end
end
