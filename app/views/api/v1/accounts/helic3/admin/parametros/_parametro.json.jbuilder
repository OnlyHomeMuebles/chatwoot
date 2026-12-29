# Serializacion explicita. La etiqueta legible sale del locale del modulo; si no
# hay etiqueta definida, cae a una version humanizada de la clave. La descripcion
# (ADM-06) explica para que sirve; sin texto, va vacia.
json.id parametro.id
json.clave parametro.clave
json.valor parametro.valor
json.unidad parametro.unidad
json.etiqueta I18n.t("helic3.parametros.#{parametro.clave}", default: parametro.clave.humanize)
json.descripcion I18n.t("helic3.parametros_descripcion.#{parametro.clave}", default: '')
