# frozen_string_literal: true

# COR-02 / COR-06: convierte una plantilla de correo en el texto final que
# recibe el cliente. El cuerpo es Markdown (lo que guarda el editor de
# Catalogos: negrita, cursiva, tachado, listas, enlaces, citas).
#
# El orden importa: primero se convierte el Markdown a HTML con los
# {{MARCADORES}} intactos, y solo despues se sustituye cada marcador por su
# dato ESCAPADO. Asi un {{CLIENTE}} que traiga <script>, ** o _ sale literal en
# el correo: ni se ejecuta ni cambia el formato. CommonMarker en modo :DEFAULT
# descarta el HTML crudo y los enlaces javascript:, asi que la plantilla
# tampoco puede inyectar nada.
module Helic3::Correos::Renderizar
  # el editor puede escapar el guion bajo al guardar ({{RADICADO\_PQR}}).
  MARCADOR = /\{\{([\w\\]+)\}\}/
  EXTENSIONES = %i[strikethrough autolink].freeze

  module_function

  # El asunto no lleva HTML; ademas se le quitan saltos de linea (defensa
  # basica contra inyeccion de cabeceras si un dato sustituido trajera uno).
  def asunto(texto, datos)
    sustituir(texto, datos) { |valor| valor }.gsub(/[\r\n]+/, ' ').strip
  end

  def cuerpo_html(texto, datos)
    html = CommonMarker.render_html(texto.to_s, :DEFAULT, EXTENSIONES)
    sustituir(html, datos) { |valor| ERB::Util.html_escape(valor) }
  end

  def sustituir(texto, datos)
    texto.to_s.gsub(MARCADOR) { yield datos[Regexp.last_match(1).delete('\\')].to_s }
  end
end
