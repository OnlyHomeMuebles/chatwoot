import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  AMPAROS,
  CANALES,
  CREADO_POR,
  ESTADOS_GARANTIA,
  PLAZOS,
  SIN_ASIGNAR,
  estaActivo,
  vacioDe,
} from './useFiltrosBandeja';

// BAN-09: opciones con su rotulo y conteo para cada filtro de la bandeja, y las
// etiquetas de los filtros activos. Lo comparten la barra, los menus de columna
// (BAN-10) y el panel (BAN-11), asi que un filtro se ve igual en los tres.
//
// Las opciones salen de GET helic3/pqr/filtros (BAN-07): catalogos activos,
// agentes, ciudades y centros de la cuenta, cada uno con su conteo. Mientras esa
// respuesta llega, los rotulos de catalogo y agentes salen de los stores, para
// que un filtro que vino en la URL se vea de inmediato.

// Clave i18n de una lista fija: TICKETS.INBOX.<GRUPO>.<VALOR>.
const GRUPOS_FIJOS = {
  plazo: 'DEADLINE',
  garantia_estado: 'WARRANTY_STATE_FILTER',
  canal: 'CHANNEL',
  creado_por: 'CREATED_BY',
  amparo: 'COVERAGE',
};
const FIJAS = {
  plazo: PLAZOS,
  garantia_estado: ESTADOS_GARANTIA,
  canal: CANALES,
  creado_por: CREADO_POR,
  amparo: AMPAROS,
};

// Rangos de fecha: un solo filtro con dos parametros.
export const RANGOS = {
  radicada: ['radicada_desde', 'radicada_hasta'],
  compra: ['compra_desde', 'compra_hasta'],
};

// AAAA-MM-DD de la fecha local (la del agente).
const aTexto = fecha =>
  [
    fecha.getFullYear(),
    String(fecha.getMonth() + 1).padStart(2, '0'),
    String(fecha.getDate()).padStart(2, '0'),
  ].join('-');

// Atajos de la fecha de radicacion (BAN-09). La clave es su rotulo en
// TICKETS.INBOX.DATES.
export const atajosFecha = (hoy = new Date()) => {
  const dia = (anio, mes, d) => aTexto(new Date(anio, mes, d));
  const [anio, mes, d] = [hoy.getFullYear(), hoy.getMonth(), hoy.getDate()];
  return [
    { clave: 'TODAY', desde: aTexto(hoy), hasta: aTexto(hoy) },
    { clave: 'LAST_7_DAYS', desde: dia(anio, mes, d - 6), hasta: aTexto(hoy) },
    { clave: 'THIS_MONTH', desde: dia(anio, mes, 1), hasta: aTexto(hoy) },
    {
      clave: 'LAST_MONTH',
      desde: dia(anio, mes - 1, 1),
      hasta: dia(anio, mes, 0),
    },
  ];
};

const aOpciones = lista =>
  (lista || []).map(x => ({ value: x.id, label: x.nombre }));

/**
 * @param {object} fuentes { filtros, opciones (ref de BAN-07), catalogos,
 *   agentes, usuarioId (refs de los stores), umbralAmarillo (ref opcional: dias
 *   habiles de «vence pronto», del meta de la bandeja) }
 */
export function useRotulosFiltros({
  filtros,
  opciones,
  catalogos,
  agentes,
  usuarioId,
  umbralAmarillo = ref(null),
}) {
  const { t, locale } = useI18n();

  // «Vence pronto» dice hasta cuantos dias habiles, si la cuenta tiene el umbral.
  const rotuloFijo = (clave, valor) => {
    const n = umbralAmarillo.value;
    if (clave === 'plazo' && valor === 'vence_pronto' && n != null)
      return t('TICKETS.INBOX.DEADLINE.VENCE_PRONTO_DAYS', { n }, n);
    return t(`TICKETS.INBOX.${GRUPOS_FIJOS[clave]}.${valor.toUpperCase()}`);
  };

  // Antes de que lleguen las opciones de BAN-07, lo que ya hay en los stores.
  const respaldo = computed(() => {
    const categorias = new Map();
    (catalogos.value.motivos_pqr || []).forEach(m => {
      if (m.categoria) categorias.set(m.categoria.id, m.categoria);
    });
    return {
      categoria_id: aOpciones([...categorias.values()]),
      tipo_id: aOpciones(catalogos.value.tipos),
      motivo_pqr_id: aOpciones(catalogos.value.motivos_pqr),
      detalle_tipificado_id: aOpciones(catalogos.value.detalles_tipificados),
      etapa_id: aOpciones(catalogos.value.etapas_pqr),
      garantia_proceso_id: aOpciones(catalogos.value.procesos_garantia),
      assignee_id: [
        { value: SIN_ASIGNAR },
        ...agentes.value.map(a => ({ value: a.id, label: a.name })),
      ],
      ciudad: [],
      centro_operacion: [],
      ...Object.fromEntries(
        Object.entries(FIJAS).map(([clave, valores]) => [
          clave,
          valores.map(value => ({ value })),
        ])
      ),
    };
  });

  // [{ value, label, count }] de cada filtro. count null = aun sin conteo.
  const listas = computed(() =>
    Object.fromEntries(
      Object.entries(respaldo.value).map(([clave, base]) => {
        const lista = opciones.value[clave] || base;
        return [
          clave,
          lista.map(op => ({
            value: op.value,
            label:
              clave === 'assignee_id' && op.value === SIN_ASIGNAR
                ? t('TICKETS.INBOX.FILTERS.UNASSIGNED')
                : op.label ||
                  (GRUPOS_FIJOS[clave] && rotuloFijo(clave, op.value)),
            count: op.count ?? null,
          })),
        ];
      })
    )
  );

  const rotulo = (clave, valor) => {
    if (GRUPOS_FIJOS[clave]) return rotuloFijo(clave, valor);
    const opcion = (listas.value[clave] || []).find(
      op => String(op.value) === String(valor)
    );
    return (
      opcion?.label ||
      (clave === 'ciudad' || clave === 'centro_operacion' ? valor : '')
    );
  };

  // Conteo de "Asignados a mi": los casos del usuario en la lista de responsables.
  const conteoMios = computed(
    () =>
      (opciones.value.assignee_id || []).find(
        op => String(op.value) === String(usuarioId.value)
      )?.count ?? null
  );

  // BAN-12: en el idioma de la cuenta, no del navegador. Chatwoot usa pt_BR;
  // Intl pide pt-BR.
  const formatoFecha = valor =>
    new Date(`${valor}T00:00:00`).toLocaleDateString(
      locale.value.replace('_', '-'),
      { day: 'numeric', month: 'short' }
    );

  const textoRango = (desdeCrudo, hastaCrudo) => {
    // Un rango al revés se muestra al derecho, como lo aplica el backend (BAN-12).
    // Las fechas son AAAA-MM-DD: compararlas como texto las ordena bien.
    const [desde, hasta] =
      desdeCrudo && hastaCrudo && desdeCrudo > hastaCrudo
        ? [hastaCrudo, desdeCrudo]
        : [desdeCrudo, hastaCrudo];
    const atajo = atajosFecha().find(
      a => a.desde === desde && a.hasta === hasta
    );
    if (atajo) return t(`TICKETS.INBOX.DATES.${atajo.clave}`);
    if (desde && hasta)
      return `${formatoFecha(desde)} – ${formatoFecha(hasta)}`;
    if (desde)
      return t('TICKETS.INBOX.DATES.FROM_DATE', { fecha: formatoFecha(desde) });
    return t('TICKETS.INBOX.DATES.UNTIL_DATE', { fecha: formatoFecha(hasta) });
  };

  const NOMBRES = {
    categoria_id: 'TICKETS.INBOX.FILTERS.CATEGORY',
    tipo_id: 'TICKETS.INBOX.FILTERS.TYPE',
    motivo_pqr_id: 'TICKETS.INBOX.FILTERS.MOTIVE',
    detalle_tipificado_id: 'TICKETS.INBOX.FILTERS.DETAIL',
    etapa_id: 'TICKETS.INBOX.FILTERS.STAGE',
    garantia: 'TICKETS.INBOX.FILTERS.WARRANTY',
    garantia_estado: 'TICKETS.INBOX.FILTERS.WARRANTY',
    garantia_proceso_id: 'TICKETS.INBOX.FILTERS.WARRANTY_PROCESS',
    plazo: 'TICKETS.INBOX.FILTERS.DEADLINE',
    radicada: 'TICKETS.INBOX.FILTERS.FILED_DATE',
    assignee_id: 'TICKETS.INBOX.FILTERS.ASSIGNEE',
    ciudad: 'TICKETS.INBOX.FILTERS.CITY',
    centro_operacion: 'TICKETS.INBOX.FILTERS.OPERATION_CENTER',
    canal: 'TICKETS.INBOX.FILTERS.CHANNEL',
    creado_por: 'TICKETS.INBOX.FILTERS.CREATED_BY',
    compra: 'TICKETS.INBOX.FILTERS.PURCHASE_DATE',
    amparo: 'TICKETS.INBOX.FILTERS.COVERAGE',
    factura: 'TICKETS.INBOX.FILTERS.INVOICE',
    producto: 'TICKETS.INBOX.FILTERS.PRODUCT',
    q: 'TICKETS.INBOX.FILTERS.SEARCH_TAG',
    sin_responder: 'TICKETS.INBOX.TABS.LABEL',
  };
  const nombre = clave => t(NOMBRES[clave]);

  // Texto del valor elegido de un filtro ('' si no hay), como lo muestran el
  // chip de la barra y la etiqueta activa.
  const resumen = clave => {
    if (RANGOS[clave]) {
      const [desde, hasta] = RANGOS[clave].map(c => filtros[c]);
      return desde || hasta ? textoRango(desde, hasta) : '';
    }
    if (clave === 'assignee_id' && filtros.mine)
      return t('TICKETS.INBOX.FILTERS.MINE');
    if (clave === 'sin_responder')
      return filtros.sin_responder ? t('TICKETS.INBOX.TABS.UNANSWERED') : '';
    // Vencimiento: estado del plazo y «Vence entre» en un solo filtro.
    // vencidas=true es el alias viejo de plazo=vencida.
    if (clave === 'plazo') {
      const estado = filtros.plazo || (filtros.vencidas ? 'vencida' : '');
      const { vence_desde: desde, vence_hasta: hasta } = filtros;
      return [
        estado && rotuloFijo('plazo', estado),
        (desde || hasta) && textoRango(desde, hasta),
      ]
        .filter(Boolean)
        .join(' · ');
    }
    // La garantia se elige en un solo boton: estado y proceso actual.
    if (clave === 'garantia')
      return ['garantia_estado', 'garantia_proceso_id']
        .map(resumen)
        .filter(Boolean)
        .join(' · ');
    const valor = filtros[clave];
    if (!estaActivo(valor)) return '';
    if (['q', 'factura', 'producto'].includes(clave)) return valor;
    return [valor]
      .flat()
      .map(v => rotulo(clave, v))
      .join(', ');
  };

  // Parametros que limpia quitar un filtro.
  const parametrosDe = clave => {
    if (RANGOS[clave]) return RANGOS[clave];
    if (clave === 'assignee_id') return ['assignee_id', 'mine'];
    if (clave === 'plazo')
      return ['plazo', 'vencidas', 'vence_desde', 'vence_hasta'];
    if (clave === 'garantia') return ['garantia_estado', 'garantia_proceso_id'];
    return [clave];
  };

  // Cuantos parametros del filtro estan activos (el numero de la cabecera de
  // cada columna, BAN-10).
  const activos = clave =>
    parametrosDe(clave).filter(c => estaActivo(filtros[c])).length;

  const quitar = clave => {
    parametrosDe(clave).forEach(c => {
      filtros[c] = vacioDe(c);
    });
  };

  // Una etiqueta por filtro activo, en el orden de la barra y luego del panel.
  const ORDEN_ETIQUETAS = [
    'sin_responder',
    'categoria_id',
    'tipo_id',
    'motivo_pqr_id',
    'etapa_id',
    'garantia_estado',
    'garantia_proceso_id',
    'plazo',
    'radicada',
    'assignee_id',
    'ciudad',
    'detalle_tipificado_id',
    'canal',
    'creado_por',
    'compra',
    'amparo',
    'centro_operacion',
    'factura',
    'producto',
    'q',
  ];
  const etiquetas = computed(() =>
    ORDEN_ETIQUETAS.map(clave => ({
      clave,
      nombre: nombre(clave),
      valor: resumen(clave),
    })).filter(e => e.valor)
  );

  return {
    listas,
    rotulo,
    resumen,
    conteoMios,
    etiquetas,
    activos,
    quitar,
    nombre,
  };
}
