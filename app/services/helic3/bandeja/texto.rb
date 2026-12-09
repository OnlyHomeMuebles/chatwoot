# frozen_string_literal: true

# BAN-12: al buscar y al comparar texto libre de la bandeja no cuentan tildes,
# mayúsculas ni espacios de más. La misma tabla en SQL y en Ruby, para que las dos
# orillas normalicen igual. No se usa unaccent: la extensión no está habilitada en
# la base y no hace falta para esto.
module Helic3::Bandeja::Texto
  CON_TILDE = 'áéíóúüñàèìòù'
  SIN_TILDE = 'aeiouunaeiou'

  module_function

  def sql_sin_tildes(expresion)
    "TRANSLATE(LOWER(#{expresion}), '#{CON_TILDE}', '#{SIN_TILDE}')"
  end

  def sin_tildes(texto)
    texto.downcase.tr(CON_TILDE, SIN_TILDE)
  end

  # Ciudad y centro de operación de la ficha son texto libre: se comparan sin
  # tildes, mayúsculas ni espacios de más. Filtros y OpcionesFiltros (que agrupa
  # las opciones) usan esta misma expresión.
  def ficha_normalizada(columna)
    sql_sin_tildes("BTRIM(REGEXP_REPLACE(helic3_ticket_datos.#{columna}, '\\s+', ' ', 'g'))")
  end
end
