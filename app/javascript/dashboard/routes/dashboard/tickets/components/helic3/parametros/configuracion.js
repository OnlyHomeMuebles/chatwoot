// Presentacion de los parametros (ADM-06): grupo, icono, orden y control van aqui,
// por clave. El nombre y la explicacion los manda el servidor (helic3.*.yml).
const GRUPOS = [
  {
    id: 'OPERACION',
    icono: 'i-lucide-shield',
    claves: [
      'amparo_garantia',
      'exigir_direccion_confirmada',
      'mostrar_solo_ticket_garantia',
      'minimo_visitas_ruta',
    ],
  },
  {
    id: 'AUTONOMIA',
    icono: 'i-lucide-zap',
    claves: [
      'autonomia_radicar_pqr',
      'autonomia_resolver_pqr',
      'umbral_confianza_agente',
      'agentes_desde_bd',
      'ventana_doble_radicacion_minutos',
    ],
  },
  {
    id: 'COMUNICACION',
    icono: 'i-lucide-mail',
    claves: [
      'correo_remitente',
      'correo_retracto',
      'bandeja_correo',
      'correos_cliente_activos',
      'correo_firma',
      'correo_sitio_web',
    ],
  },
  {
    id: 'PLAZOS',
    icono: 'i-lucide-clock',
    claves: [
      'plazo_respuesta_pqr',
      'plazo_total_garantia',
      'meta_interna_garantia',
      'plazo_retracto',
    ],
  },
  {
    id: 'ALERTAS',
    icono: 'i-lucide-activity',
    claves: [
      'umbral_verde_garantia',
      'umbral_amarillo_garantia',
      'umbral_verde_pqr',
      'umbral_amarillo_pqr',
    ],
  },
  {
    id: 'MENSAJES',
    icono: 'i-lucide-message-square',
    claves: [
      'mensaje_bienvenida',
      'aviso_datos_personales',
      'enlace_politica_datos',
      'mensaje_solicitud_datos',
      'mensaje_visita_tecnica',
      'mensaje_recoleccion',
      'mensaje_cambio_producto',
    ],
  },
  {
    id: 'COMPRAS',
    icono: 'i-lucide-database',
    claves: ['erp_cache_horas', 'erp_meses_compras', 'producto_sin_registro'],
  },
];

// El sistema admite claves que no se siembran (correo_logo_url, correo_url_*,
// correo_destino_pruebas): no pueden quedar ocultas.
const OTROS = { id: 'OTROS', icono: 'i-lucide-sliders-horizontal' };

export const agrupar = parametros => {
  const porClave = new Map(parametros.map(p => [p.clave, p]));
  const grupos = GRUPOS.map(({ id, icono, claves }) => ({
    id,
    icono,
    items: claves.filter(c => porClave.has(c)).map(c => porClave.get(c)),
  }));
  const conocidas = new Set(GRUPOS.flatMap(g => g.claves));
  const otros = parametros.filter(p => !conocidas.has(p.clave));
  return [...grupos, { ...OTROS, items: otros }].filter(g => g.items.length);
};

// El control sale de la unidad; aqui van solo los textos que no son una linea.
const CONTROL_POR_CLAVE = {
  autonomia_radicar_pqr: 'autonomia',
  autonomia_resolver_pqr: 'autonomia',
  correo_firma: 'area',
  mensaje_bienvenida: 'area',
  aviso_datos_personales: 'area',
  mensaje_solicitud_datos: 'area',
  mensaje_visita_tecnica: 'area',
  mensaje_recoleccion: 'area',
  mensaje_cambio_producto: 'area',
};
const CONTROL_POR_UNIDAD = { booleano: 'interruptor', texto: 'texto' };

export const controlDe = ({ clave, unidad }) =>
  CONTROL_POR_CLAVE[clave] || CONTROL_POR_UNIDAD[unidad] || 'numero';

// «cantidad» no dice de que: la unidad visible depende de la clave.
const UNIDAD_POR_CLAVE = {
  minimo_visitas_ruta: 'visitas',
  ventana_doble_radicacion_minutos: 'minutos',
  erp_cache_horas: 'horas',
};
const SIN_UNIDAD = ['booleano', 'texto', 'cantidad'];

export const unidadVisible = ({ clave, unidad }) =>
  UNIDAD_POR_CLAVE[clave] || (SIN_UNIDAD.includes(unidad) ? '' : unidad);

// Igual que valor_booleano en el servidor (ActiveModel::Type::Boolean): solo esto
// es falso. Hasta ADM-06 el valor se escribia a mano.
const FALSOS = ['false', 'FALSE', 'f', 'F', 'off', 'OFF', '0'];
export const esVerdadero = valor => !FALSOS.includes(valor);

export const AUTONOMIAS = ['propone', 'ejecuta'];
// Cualquier otro valor lo interpreta el servidor como «propone».
export const autonomiaDe = valor =>
  valor === 'ejecuta' ? 'ejecuta' : 'propone';

// Sin ceros a la izquierda: Integer('015') en Ruby es octal.
const ENTERO = /^(0|[1-9]\d*)$/;

// Devuelve que esta mal (VACIO, ENTERO, PORCENTAJE) o '' si el valor sirve.
export const problemaDe = (parametro, valor) => {
  if (!valor.trim()) return 'VACIO';
  if (controlDe(parametro) !== 'numero') return '';
  if (parametro.unidad === 'porcentaje') {
    return ENTERO.test(valor) && Number(valor) <= 100 ? '' : 'PORCENTAJE';
  }
  return ENTERO.test(valor) ? '' : 'ENTERO';
};
