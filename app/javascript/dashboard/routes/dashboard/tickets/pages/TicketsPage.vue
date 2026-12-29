<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useRoute, useRouter } from 'vue-router';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import MenuColumna from '../components/helic3/MenuColumna.vue';
import ContenidoFiltro from '../components/helic3/ContenidoFiltro.vue';
import BarraFiltros from '../components/helic3/BarraFiltros.vue';
import EtiquetasActivas from '../components/helic3/EtiquetasActivas.vue';
import MasFiltros from '../components/helic3/MasFiltros.vue';
import PqrInboxAPI from 'dashboard/api/pqr';
import {
  columnaDeOrden,
  estaActivo,
  useFiltrosBandeja,
} from '../composables/helic3/useFiltrosBandeja';
import { useOpcionesFiltros } from '../composables/helic3/useOpcionesFiltros';
import { useRotulosFiltros } from '../composables/helic3/useRotulosFiltros';
import { downloadBlobResponse } from 'dashboard/helper/helic3/downloadHelper';

// Bandeja de PQR (BAN-01 + VIS-02). Usa su store propio (pqrInbox), NO el del panel
// de conversacion. Los filtros, la paginacion y las metricas se resuelven en el
// servidor (GET helic3/pqr). El semaforo se deriva en cliente con los umbrales.
const store = useStore();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();

const records = useMapGetter('pqrInbox/getRecords');
const meta = useMapGetter('pqrInbox/getMeta');
const uiFlags = useMapGetter('pqrInbox/getUIFlags');
const catalogos = useMapGetter('tickets/getCatalogos');
const agents = useMapGetter('agents/getAgents');
const usuarioId = useMapGetter('getCurrentUserID');

// BAN-07: opciones y conteos de cada filtro con los mismos parametros de la
// tabla (sin la pagina).
const { opciones, cargarOpciones } = useOpcionesFiltros();

const cargar = async consulta => {
  const { page, ...parametros } = consulta;
  cargarOpciones(parametros);
  try {
    await store.dispatch('pqrInbox/fetch', consulta);
  } catch (error) {
    useAlert(t('TICKETS.INBOX.ERROR'));
  }
};

// BAN-08: filtros, busqueda, orden (BAN-03, en el servidor) y pagina viven en
// la URL. Se restauran de ella antes de la primera carga, asi que al volver del
// expediente, con F5 o con un enlace copiado la bandeja queda igual.
const {
  filtros,
  orden,
  pagina,
  parametros: parametrosVista,
  consulta,
  query: queryDeVista,
  guardarEnUrl,
  ordenarPor,
  irAPagina,
  limpiarTodo,
  descartarSinOpcion,
} = useFiltrosBandeja(cargar);

// BAN-09: rotulos, opciones y etiquetas activas de cada filtro.
const { listas, resumen, conteoMios, etiquetas, activos, quitar } =
  useRotulosFiltros({
    filtros,
    opciones,
    catalogos,
    agentes: agents,
    usuarioId,
    umbralAmarillo: computed(() => meta.value.umbralAmarillo ?? null),
  });

// Rotulo en mayusculas pequeñas de cada grupo (pestañas, garantia, barra).
const CLASE_ROTULO_GRUPO =
  'text-[0.6875rem] font-medium tracking-wider uppercase text-n-slate-10 whitespace-nowrap';

// Varios parametros a la vez (p. ej. un rango de fechas) = una sola recarga.
const cambiar = cambios => Object.assign(filtros, cambios);

// MAN-02: «Nueva PQR» navega a la pagina de radicacion manual (wizard de 2 pasos).
// El diálogo del panel de conversacion no cambia (vive en ConversationTickets).
const abrirNuevaPqr = () =>
  router.push({
    name: 'helic3_pqr_nueva',
    params: { accountId: route.params.accountId },
  });

// BAN-04: descarga todos los expedientes de la vista (sin paginar) en CSV.
const exportando = ref(false);
const exportar = async () => {
  exportando.value = true;
  try {
    const response = await PqrInboxAPI.exportar(parametrosVista());
    downloadBlobResponse(response, 'pqr-garantias.csv');
  } catch (error) {
    useAlert(t('TICKETS.INBOX.EXPORT_ERROR'));
  } finally {
    exportando.value = false;
  }
};

onMounted(() => {
  store
    .dispatch('tickets/getCatalogos')
    .catch(() => useAlert(t('TICKETS.INBOX.CATALOGS_ERROR')));
  store.dispatch('agents/get');
  // Si la URL traia valores invalidos, queda sin ellos.
  guardarEnUrl();
  cargar(consulta());
});

// Clic en la fila navega al detalle (DET-01) con la vista actual en la query:
// «volver» del expediente la devuelve tal cual, pagina incluida.
const irAlDetalle = fila => {
  router.push({
    name: 'helic3_pqr_detail',
    params: { accountId: route.params.accountId, id: fila.id },
    query: queryDeVista(),
  });
};

// BAN-08: un id de la URL que no esta en su lista (catalogo o agentes) se
// descarta en cuanto la lista llega.
const CON_LISTA = [
  'categoria_id',
  'tipo_id',
  'motivo_pqr_id',
  'detalle_tipificado_id',
  'etapa_id',
  'garantia_proceso_id',
  'assignee_id',
];
watch(
  listas,
  () =>
    CON_LISTA.forEach(clave =>
      descartarSinOpcion(
        clave,
        listas.value[clave].map(op => op.value)
      )
    ),
  { immediate: true }
);

// BAN-09: «Garantía vinculada» resume garantia_estado en tres opciones. Un
// estado de garantía (en proceso, finalizada) cuenta como «Con garantía».
// Los rotulos se calculan al usarse: el idioma puede cargar despues del montaje.
const GARANTIA_VINCULADA = computed(() => [
  { value: '', label: t('TICKETS.INBOX.LINKED_WARRANTY.ALL') },
  { value: 'con_garantia', label: t('TICKETS.INBOX.LINKED_WARRANTY.WITH') },
  { value: 'sin_garantia', label: t('TICKETS.INBOX.LINKED_WARRANTY.WITHOUT') },
]);
const garantiaVinculada = computed(() => {
  const estado = filtros.garantia_estado;
  if (!estado || estado === 'sin_garantia') return estado;
  return 'con_garantia';
});
const elegirGarantiaVinculada = valor => {
  if (valor === garantiaVinculada.value) return;
  cambiar(
    valor === 'sin_garantia'
      ? { garantia_estado: valor, garantia_proceso_id: '' }
      : { garantia_estado: valor }
  );
};

const totalPaginas = computed(() =>
  Math.max(1, Math.ceil((meta.value.count || 0) / (meta.value.perPage || 25)))
);

// Tabbar por estado. "Sin responder" es un filtro propio; "En análisis" y
// "Respondidas" mapean a la etapa por su codigo del catalogo.
const TABS = computed(() => [
  { key: 'all', label: t('TICKETS.INBOX.TABS.ALL') },
  { key: 'unanswered', label: t('TICKETS.INBOX.TABS.UNANSWERED') },
  { key: 'in_review', label: t('TICKETS.INBOX.TABS.IN_REVIEW') },
  { key: 'answered', label: t('TICKETS.INBOX.TABS.ANSWERED') },
]);
const etapaIdPorCodigo = codigo =>
  (catalogos.value.etapas_pqr || []).find(e => e.codigo === codigo)?.id || '';

// BAN-08: la pestaña se deduce de los filtros (que vienen de la URL), no se
// guarda aparte. BAN-12: una etapa sin pestaña propia (p. ej. Nuevo) no deja
// ninguna marcada.
const TAB_POR_ETAPA = { en_gestion: 'in_review', solucionado: 'answered' };
const tabActivo = computed(() => {
  if (filtros.sin_responder) return 'unanswered';
  if (!estaActivo(filtros.etapa_id)) return 'all';
  const etapa = (catalogos.value.etapas_pqr || []).find(
    e => String(e.id) === String(filtros.etapa_id)
  );
  return TAB_POR_ETAPA[etapa?.codigo] || null;
});

const aplicarTab = key => {
  filtros.sin_responder = key === 'unanswered';
  if (key === 'in_review') filtros.etapa_id = etapaIdPorCodigo('en_gestion');
  else if (key === 'answered')
    filtros.etapa_id = etapaIdPorCodigo('solucionado');
  else filtros.etapa_id = '';
};

// VIS-06: solo las tarjetas cuyo filtro devuelve exactamente el mismo conjunto que la
// tarjeta resume son clickeables (Sin responder y Abren garantía). Las demás (Dentro del
// plazo, Vencen esta semana, Radicadas) miden un universo distinto al de su filtro y
// quedan informativas. Reusan el estado del tabbar y del segmentado de garantía, sin duplicarlo.
const tarjetaActiva = clave =>
  (clave === 'unanswered' && tabActivo.value === 'unanswered') ||
  (clave === 'con_garantia' && garantiaVinculada.value === 'con_garantia');
// La tarjeta cuenta respetando los filtros activos (la etapa incluida), así que
// togglea solo su filtro y conserva los demás; no reusa aplicarTab, que es del
// tabbar y ahí sí limpia la etapa (revisión de Jhan, VIS-06).
const alternarTarjeta = clave => {
  if (clave === 'unanswered')
    cambiar({ sin_responder: !filtros.sin_responder });
  else if (clave === 'con_garantia')
    elegirGarantiaVinculada(
      tarjetaActiva('con_garantia') ? '' : 'con_garantia'
    );
};

// El color del semaforo se deriva: dias_habiles_restantes contra los umbrales del
// meta. No se duplica la regla de dias habiles; solo el mapeo trivial a color.
const semaforoDeFila = fila => {
  const dias = fila.dias_habiles_restantes;
  const { umbralVerde, umbralAmarillo } = meta.value;
  if (
    typeof dias !== 'number' ||
    umbralVerde == null ||
    umbralAmarillo == null
  ) {
    return null;
  }
  if (dias >= umbralVerde) return 'verde';
  if (dias >= umbralAmarillo) return 'amarillo';
  return 'rojo';
};

const semaforoDotClass = semaforo =>
  ({ verde: 'bg-n-teal-9', amarillo: 'bg-n-amber-9', rojo: 'bg-n-ruby-9' })[
    semaforo
  ] || '';

const rangoTexto = computed(() =>
  t('TICKETS.INBOX.COUNT', {
    shown: records.value.length,
    total: meta.value.count,
  })
);

const estaVencido = fila =>
  !fila.reloj_detenido &&
  fila.plazo_respuesta_vence_at &&
  new Date(fila.plazo_respuesta_vence_at) < new Date();

// Cinco metricas (VIS-02): valor, unidad pequeña y linea de contexto. Los
// porcentajes se calculan sobre el total del filtro (meta.count).
const metricas = computed(() => meta.value.metricas);
// ruby queda reservado para vencido (el chip de la columna Plazo ya lo usa);
// "vencen esta semana" es una alerta previa, no un incumplimiento, por eso va
// en ambar (revision de Jhan en VIS-02).
const metricaValueClass = tone =>
  ({ good: 'text-n-teal-11', caution: 'text-n-amber-11' })[tone] ||
  'text-n-slate-12';

const metricasCards = computed(() => {
  const m = metricas.value;
  if (!m) return [];
  const total = meta.value.count || 0;
  const pct = n => (total ? Math.round((n / total) * 100) : 0);
  const ratio = n => t('TICKETS.INBOX.METRICS.RATIO', { n, total });
  return [
    {
      label: t('TICKETS.INBOX.METRICS.FILED'),
      value: m.radicadas,
      context: t('TICKETS.INBOX.METRICS.FILED_CTX', { n: m.radicadas_mes }),
    },
    {
      label: t('TICKETS.INBOX.METRICS.ON_TIME'),
      value: pct(m.dentro_plazo),
      unit: '%',
      tone: 'good',
      context: ratio(m.dentro_plazo),
    },
    {
      label: t('TICKETS.INBOX.METRICS.UNANSWERED'),
      value: m.sin_responder,
      context: '',
      clave: 'unanswered',
    },
    {
      label: t('TICKETS.INBOX.METRICS.WARRANTY'),
      value: pct(m.abren_garantia),
      unit: '%',
      context: ratio(m.abren_garantia),
      clave: 'con_garantia',
    },
    {
      label: t('TICKETS.INBOX.METRICS.DUE_WEEK'),
      value: m.vencen_semana,
      tone: m.vencen_semana ? 'caution' : '',
      context: t('TICKETS.INBOX.METRICS.DUE_WEEK_CTX'),
    },
  ];
});

// Etapa como chip (colores del mockup v12): Nuevo azul, En gestión ámbar,
// Solucionado verde. El default (Nuevo y cualquier otro) queda azul.
const etapaTagClass = codigo =>
  ({
    en_gestion: 'bg-n-amber-3 text-n-amber-11',
    solucionado: 'bg-n-teal-3 text-n-teal-11',
  })[codigo] || 'bg-n-blue-3 text-n-blue-11';

// BAN-03: la columna Garantia destaca el proceso actual (incluido el terminal con
// el que cerro) como chip: ambar mientras sigue en proceso, verde al finalizar.
const garantiaChip = garantia => {
  const finalizada = garantia.estado === 'finalizada';
  return {
    text: garantia.proceso || t('TICKETS.INBOX.WARRANTY_STATE.NO_PROCESS'),
    cls: finalizada
      ? 'bg-n-teal-3 text-n-teal-11'
      : 'bg-n-amber-3 text-n-amber-11',
    estado: finalizada
      ? t('TICKETS.INBOX.WARRANTY_STATE.FINISHED')
      : t('TICKETS.INBOX.WARRANTY_STATE.IN_PROGRESS'),
  };
};

// BAN-10: cada columna con su clave de orden (la que entiende el backend), el
// filtro de la barra que trae su menu con el titulo de su seccion, el buscador
// (Cliente y Radicado buscan con q) y la pista del tipo de dato al pie.
const seccion = clave => t(`TICKETS.INBOX.SORT.SECTIONS.${clave}`);
const pista = clave => t(`TICKETS.INBOX.SORT.HINTS.${clave}`);
const COLUMNAS = computed(() => [
  {
    key: 'cliente',
    label: t('TICKETS.INBOX.COLUMNS.CLIENT'),
    filtro: 'q',
    buscar: t('TICKETS.INBOX.SORT.CLIENT_PLACEHOLDER'),
    pista: pista('TEXT'),
    cls: 'px-6',
  },
  {
    key: 'radicado',
    label: t('TICKETS.INBOX.COLUMNS.RADICADO'),
    filtro: 'categoria_id',
    titulo: seccion('CATEGORY'),
    buscar: t('TICKETS.INBOX.SORT.RADICADO_PLACEHOLDER'),
    pista: pista('SEQUENCE'),
  },
  {
    key: 'motivo',
    label: t('TICKETS.INBOX.COLUMNS.MOTIVE'),
    filtro: 'motivo_pqr_id',
    titulo: seccion('MOTIVE'),
    pista: pista('CATALOG'),
  },
  {
    key: 'etapa',
    label: t('TICKETS.INBOX.COLUMNS.STAGE_PQR'),
    filtro: 'etapa_id',
    titulo: seccion('STAGE'),
    pista: pista('FLOW'),
  },
  {
    key: 'garantia',
    label: t('TICKETS.INBOX.COLUMNS.WARRANTY'),
    filtro: 'garantia',
  },
  {
    key: 'vencimiento',
    label: t('TICKETS.INBOX.COLUMNS.CLOCK'),
    filtro: 'plazo',
    pista: pista('BUSINESS_DAYS'),
  },
  {
    key: 'responsable',
    label: t('TICKETS.INBOX.COLUMNS.ASSIGNEE'),
    filtro: 'assignee_id',
    titulo: seccion('ASSIGNEE'),
    pista: pista('PERSON_OR_TEAM'),
  },
]);

// Sin orden pedido, la bandeja va por radicado de mayor a menor (BAN-06) y la
// cabecera lo muestra asi.
const ORDEN_POR_DEFECTO = { sort: 'radicado', direction: 'desc' };
const ordenVisible = computed(() => (orden.sort ? orden : ORDEN_POR_DEFECTO));

// Plazo como chip con punto de semaforo: respondida dentro del plazo, vencida,
// dias restantes, o una raya. Conserva la regla: sin umbrales, no se pinta color.
const relojPill = fila => {
  if (fila.respondida_at) {
    return {
      text: t('TICKETS.INBOX.CLOCK.ANSWERED'),
      cls: 'bg-n-teal-3 text-n-teal-11',
      dot: 'bg-n-teal-9',
    };
  }
  if (fila.reloj_detenido) {
    return {
      text: t('TICKETS.INBOX.CLOCK.FROZEN'),
      cls: 'bg-n-slate-3 text-n-slate-11',
      dot: 'bg-n-slate-9',
    };
  }
  if (estaVencido(fila)) {
    const dias =
      typeof fila.dias_habiles_restantes === 'number'
        ? Math.abs(fila.dias_habiles_restantes)
        : null;
    return {
      text:
        dias != null
          ? t('TICKETS.CLOCK.OVERDUE', { days: dias })
          : t('TICKETS.INBOX.CLOCK.OVERDUE'),
      cls: 'bg-n-ruby-3 text-n-ruby-11',
      dot: 'bg-n-ruby-9',
    };
  }
  if (typeof fila.dias_habiles_restantes === 'number') {
    const sem = semaforoDeFila(fila);
    const cls =
      {
        verde: 'bg-n-teal-3 text-n-teal-11',
        amarillo: 'bg-n-amber-3 text-n-amber-11',
        rojo: 'bg-n-ruby-3 text-n-ruby-11',
      }[sem] || 'bg-n-slate-3 text-n-slate-11';
    return {
      text: t('TICKETS.CLOCK.REMAINING', { days: fila.dias_habiles_restantes }),
      cls,
      dot: semaforoDotClass(sem) || 'bg-n-slate-9',
    };
  }
  return null;
};
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-background">
    <!-- Cabecera: titulo, subtitulo, acciones y tira de metricas -->
    <header
      class="flex flex-col gap-4 px-6 py-4 border-b border-n-weak bg-n-slate-3 shrink-0"
    >
      <div class="flex flex-wrap items-end gap-3">
        <div class="flex flex-col gap-1 min-w-0">
          <h1 class="mb-0 font-serif text-2xl font-medium text-n-slate-12">
            {{ t('TICKETS.INBOX.TITLE') }}
          </h1>
          <p class="mb-0 text-sm text-n-slate-11">
            {{ t('TICKETS.INBOX.SUBTITLE') }}
          </p>
        </div>
        <div class="flex-1" />
        <Button
          :label="t('TICKETS.INBOX.EXPORT')"
          variant="outline"
          color="slate"
          size="sm"
          :is-loading="exportando"
          :disabled="exportando"
          @click="exportar"
        />
        <Button
          :label="t('TICKETS.INBOX.NEW')"
          icon="i-lucide-plus"
          color="blue"
          size="sm"
          @click="abrirNuevaPqr"
        />
      </div>

      <div
        v-if="metricasCards.length"
        class="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5"
      >
        <component
          :is="tarjeta.clave ? 'button' : 'div'"
          v-for="tarjeta in metricasCards"
          :key="tarjeta.label"
          :type="tarjeta.clave ? 'button' : undefined"
          class="flex flex-col gap-0.5 p-3 text-left border border-solid rounded-xl bg-n-solid-1"
          :class="[
            tarjeta.clave
              ? 'cursor-pointer transition-colors hover:border-n-slate-7'
              : '',
            tarjetaActiva(tarjeta.clave)
              ? 'border-n-blue-9 ring-1 ring-n-blue-9'
              : 'border-n-weak',
          ]"
          :aria-pressed="
            tarjeta.clave ? tarjetaActiva(tarjeta.clave) : undefined
          "
          @click="tarjeta.clave && alternarTarjeta(tarjeta.clave)"
        >
          <span class="text-xs text-n-slate-11">{{ tarjeta.label }}</span>
          <span
            class="flex items-baseline gap-0.5 text-2xl font-semibold leading-none tracking-tight tabular-nums"
            :class="metricaValueClass(tarjeta.tone)"
          >
            {{ tarjeta.value }}
            <span
              v-if="tarjeta.unit"
              class="text-sm font-medium text-n-slate-10"
            >
              {{ tarjeta.unit }}
            </span>
          </span>
          <span v-if="tarjeta.context" class="text-xs text-n-slate-10">
            {{ tarjeta.context }}
          </span>
        </component>
      </div>
    </header>

    <!-- Tarjeta contenedora con su cabecera (tabbar + filtros) y la tabla -->
    <div class="flex-1 p-6 overflow-hidden">
      <div
        class="flex flex-col h-full overflow-hidden rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
      >
        <div class="flex flex-col gap-3 p-3 border-b border-n-weak shrink-0">
          <div class="flex flex-wrap items-center gap-x-5 gap-y-3">
            <div class="flex items-center gap-3">
              <span :class="CLASE_ROTULO_GRUPO">
                {{ t('TICKETS.INBOX.TABS.LABEL') }}
              </span>
              <div
                class="flex items-center gap-4"
                role="tablist"
                :aria-label="t('TICKETS.INBOX.TABS.LABEL')"
              >
                <button
                  v-for="tab in TABS"
                  :key="tab.key"
                  type="button"
                  role="tab"
                  class="text-sm"
                  :class="
                    tabActivo === tab.key
                      ? 'text-n-slate-12 font-semibold'
                      : 'text-n-slate-11 hover:text-n-slate-12'
                  "
                  :aria-selected="tabActivo === tab.key"
                  @click="aplicarTab(tab.key)"
                >
                  <!-- el subrayado va en el span: la base global quita el borde a los botones -->
                  <span
                    class="block py-1 border-b-2"
                    :class="
                      tabActivo === tab.key
                        ? 'border-n-slate-12'
                        : 'border-transparent'
                    "
                  >
                    {{ tab.label }}
                  </span>
                </button>
              </div>
            </div>
            <span class="w-px h-5 bg-n-weak" aria-hidden="true" />
            <div class="flex items-center gap-3">
              <span :class="CLASE_ROTULO_GRUPO">
                {{ t('TICKETS.INBOX.LINKED_WARRANTY.LABEL') }}
              </span>
              <div class="flex gap-0.5 p-0.5 rounded-lg bg-n-alpha-2">
                <button
                  v-for="opcion in GARANTIA_VINCULADA"
                  :key="opcion.value || 'todas'"
                  type="button"
                  class="px-3 py-1 text-sm rounded-md"
                  :class="
                    garantiaVinculada === opcion.value
                      ? 'bg-n-solid-1 text-n-slate-12 font-medium shadow-sm'
                      : 'text-n-slate-11 hover:text-n-slate-12'
                  "
                  :aria-pressed="garantiaVinculada === opcion.value"
                  @click="elegirGarantiaVinculada(opcion.value)"
                >
                  {{ opcion.label }}
                </button>
              </div>
            </div>
            <label
              class="flex items-center flex-1 h-8 gap-2 px-3 border rounded-lg ms-auto min-w-60 max-w-80 bg-n-solid-1 border-n-weak focus-within:border-n-blue-9"
            >
              <Icon
                icon="i-lucide-search"
                class="size-4 shrink-0 text-n-slate-10"
              />
              <input
                v-model="filtros.q"
                type="search"
                :placeholder="t('TICKETS.INBOX.FILTERS.SEARCH')"
                :aria-label="t('TICKETS.INBOX.FILTERS.SEARCH')"
                class="flex-1 min-w-0 h-full p-0 m-0 text-sm bg-transparent border-none reset-base focus:outline-none text-n-slate-12"
              />
            </label>
          </div>

          <BarraFiltros
            :filtros="filtros"
            :listas="listas"
            :resumen="resumen"
            :conteo-mios="conteoMios"
            @cambiar="cambiar"
            @quitar="quitar"
          >
            <MasFiltros
              :filtros="filtros"
              :listas="listas"
              :parametros="parametrosVista"
              :resumen="resumen"
              @aplicar="cambiar"
            />
          </BarraFiltros>

          <EtiquetasActivas
            v-if="etiquetas.length"
            :etiquetas="etiquetas"
            :total="meta.count || 0"
            @quitar="quitar"
            @limpiar-todo="limpiarTodo"
          />
        </div>

        <div class="flex-1 overflow-auto">
          <div
            v-if="uiFlags.isFetching"
            class="flex items-center justify-center py-12 text-n-slate-11"
          >
            <Spinner :size="24" />
          </div>
          <div
            v-else-if="!records.length"
            class="flex items-center justify-center py-12 text-n-slate-11"
          >
            {{ t('TICKETS.INBOX.EMPTY') }}
          </div>
          <table v-else class="w-full text-sm">
            <thead
              class="sticky top-0 z-10 text-left bg-n-solid-1 text-n-slate-11"
            >
              <tr class="border-b border-n-weak">
                <th
                  v-for="(columna, indice) in COLUMNAS"
                  :key="columna.key"
                  class="py-3 font-medium"
                  :class="columna.cls || 'px-4'"
                  :aria-sort="
                    columnaDeOrden(ordenVisible.sort) === columna.key
                      ? ordenVisible.direction === 'asc'
                        ? 'ascending'
                        : 'descending'
                      : undefined
                  "
                >
                  <MenuColumna
                    :label="columna.label"
                    :columna="columna.key"
                    :orden="ordenVisible"
                    :ordenado="Boolean(orden.sort)"
                    :activos="activos(columna.filtro)"
                    :pista="columna.pista"
                    :alinear-final="indice >= COLUMNAS.length - 2"
                    @ordenar="ordenarPor"
                  >
                    <template #default="{ cerrar }">
                      <ContenidoFiltro
                        v-if="columna.buscar"
                        clave="q"
                        :filtros="filtros"
                        :listas="listas"
                        :titulo="t('TICKETS.INBOX.SORT.SEARCH')"
                        :placeholder="columna.buscar"
                        @cambiar="cambiar"
                      />
                      <div
                        v-if="columna.buscar && columna.filtro !== 'q'"
                        class="h-px my-1 bg-n-weak"
                      />
                      <ContenidoFiltro
                        v-if="columna.filtro !== 'q'"
                        :clave="columna.filtro"
                        :filtros="filtros"
                        :listas="listas"
                        :conteo-mios="conteoMios"
                        :titulo="columna.titulo"
                        @cambiar="cambiar"
                        @listo="cerrar"
                      />
                    </template>
                  </MenuColumna>
                </th>
              </tr>
            </thead>
            <tbody>
              <tr
                v-for="fila in records"
                :key="fila.id"
                class="border-b cursor-pointer border-n-weak hover:bg-n-alpha-1 focus-visible:bg-n-alpha-1"
                role="button"
                tabindex="0"
                @click="irAlDetalle(fila)"
                @keydown.enter="irAlDetalle(fila)"
                @keydown.space.prevent="irAlDetalle(fila)"
              >
                <td class="px-6 py-3">
                  <p class="mb-0 font-medium text-n-slate-12">
                    {{ fila.cliente?.nombre || fila.title }}
                  </p>
                  <p class="mb-0 tabular-nums text-n-slate-11">
                    {{ fila.cliente?.documento || t('TICKETS.INBOX.PENDING') }}
                  </p>
                </td>
                <td class="px-4 py-3">
                  <p class="mb-0 font-medium tabular-nums text-n-slate-12">
                    {{ fila.numero_radicado || t('TICKETS.INBOX.NO_RADICADO') }}
                  </p>
                  <p class="mb-0 text-xs text-n-slate-10">
                    {{
                      [fila.categoria?.nombre, fila.tipo?.nombre]
                        .filter(Boolean)
                        .join(' · ')
                    }}
                  </p>
                </td>
                <td class="px-4 py-3">
                  <p class="mb-0 text-n-slate-12">
                    {{ fila.motivo_pqr?.nombre || t('TICKETS.INBOX.PENDING') }}
                  </p>
                  <p v-if="fila.ciudad" class="mb-0 text-xs text-n-slate-10">
                    {{ fila.ciudad }}
                  </p>
                </td>
                <td class="px-4 py-3">
                  <div class="flex flex-wrap items-center gap-1">
                    <span
                      v-if="fila.etapa"
                      class="px-2 py-0.5 text-xs font-medium rounded-md"
                      :class="etapaTagClass(fila.etapa.codigo)"
                    >
                      {{ fila.etapa.nombre }}
                    </span>
                    <span v-else class="text-n-slate-10">—</span>
                    <span
                      v-if="fila.escalamiento"
                      class="px-2 py-0.5 text-xs font-medium rounded-md bg-n-amber-3 text-n-amber-11"
                    >
                      {{ fila.escalamiento }}
                    </span>
                  </div>
                </td>
                <td class="px-4 py-3">
                  <div
                    v-if="fila.garantia"
                    class="flex flex-col items-start gap-1"
                  >
                    <span
                      class="px-2 py-0.5 text-xs font-medium rounded-md"
                      :class="garantiaChip(fila.garantia).cls"
                    >
                      {{ garantiaChip(fila.garantia).text }}
                    </span>
                    <span class="text-xs tabular-nums text-n-slate-10">
                      {{
                        t('TICKETS.INBOX.WARRANTY_STATE.SUMMARY', {
                          numero: fila.garantia.numero_radicado,
                          estado: garantiaChip(fila.garantia).estado,
                        })
                      }}
                    </span>
                  </div>
                  <span v-else class="text-n-slate-10">—</span>
                </td>
                <td class="px-4 py-3">
                  <span
                    v-if="relojPill(fila)"
                    class="inline-flex items-center gap-1.5 px-2 py-0.5 text-xs font-medium rounded-md"
                    :class="relojPill(fila).cls"
                  >
                    <span
                      class="rounded-full size-1.5"
                      :class="relojPill(fila).dot"
                    />
                    {{ relojPill(fila).text }}
                  </span>
                  <span v-else class="text-n-slate-10">—</span>
                </td>
                <td class="px-4 py-3">
                  <div class="flex items-center gap-2">
                    <Avatar
                      v-if="fila.assignee"
                      :name="fila.assignee.name"
                      :src="fila.assignee.thumbnail"
                      :size="24"
                      rounded-full
                    />
                    <span
                      v-else
                      class="flex items-center justify-center rounded-full size-6 shrink-0 bg-n-alpha-2"
                    >
                      <Icon
                        icon="i-lucide-user"
                        class="size-3.5 text-n-slate-10"
                      />
                    </span>
                    <span class="text-n-slate-11">
                      {{ fila.assignee?.name || t('TICKETS.UNASSIGNED') }}
                    </span>
                  </div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <div
          class="flex items-center justify-between gap-3 p-3 border-t border-n-weak shrink-0"
        >
          <span class="text-xs text-n-slate-10">{{ rangoTexto }}</span>
          <div class="flex items-center gap-3">
            <Button
              :label="t('TICKETS.INBOX.PAGINATION.PREV')"
              icon="i-lucide-chevron-left"
              variant="outline"
              color="slate"
              size="xs"
              :disabled="pagina <= 1"
              @click="irAPagina(pagina - 1)"
            />
            <span class="text-sm tabular-nums text-n-slate-11">
              {{
                t('TICKETS.INBOX.PAGINATION.PAGE', {
                  page: pagina,
                  total: totalPaginas,
                })
              }}
            </span>
            <Button
              :label="t('TICKETS.INBOX.PAGINATION.NEXT')"
              icon="i-lucide-chevron-right"
              trailing-icon
              variant="outline"
              color="slate"
              size="xs"
              :disabled="pagina >= totalPaginas"
              @click="irAPagina(pagina + 1)"
            />
          </div>
        </div>
      </div>
    </div>
  </div>
</template>
