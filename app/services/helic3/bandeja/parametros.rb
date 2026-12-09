# frozen_string_literal: true

# BAN-05: lectura validada de los parámetros de la Bandeja de PQR. Todo lo que no
# tenga la forma esperada se descarta: los filtros lo ignoran sin error.
class Helic3::Bandeja::Parametros
  FECHA = /\A\d{4}-\d{2}-\d{2}\z/

  def initialize(params)
    @params = params
  end

  # Uno o varios valores de texto (canal=whatsapp o canal[]=whatsapp&canal[]=manual).
  # Cualquier otra forma (hash, nulo) se ignora.
  def valores(clave)
    crudo = @params[clave]
    lista = crudo.is_a?(Array) ? crudo : [crudo]
    lista.filter_map { |valor| valor.to_s.strip.presence if valor.is_a?(String) || valor.is_a?(Integer) }
  end

  def ids(clave)
    valores(clave).grep(/\A\d+\z/)
  end

  def uno_de(clave, permitidos)
    valores(clave) & permitidos
  end

  def texto(clave)
    valores(clave).first
  end

  def verdadero?(clave)
    ActiveModel::Type::Boolean.new.cast(@params[clave]) == true
  end

  # Solo AAAA-MM-DD y una fecha que exista.
  def fecha(clave)
    valor = texto(clave)
    return nil unless valor&.match?(FECHA)

    Date.strptime(valor, '%Y-%m-%d')
  rescue Date::Error
    nil
  end
end
