<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ComboBarLineChart from 'dashboard/components-next/helic3/ComboBarLineChart.vue';
import MultiSeriesBarChart from 'dashboard/components-next/helic3/MultiSeriesBarChart.vue';
import HorizontalBarChart from 'dashboard/components-next/helic3/HorizontalBarChart.vue';
import KpiCard from 'dashboard/components-next/helic3/KpiCard.vue';
import BloqueIndicador from 'dashboard/components-next/helic3/BloqueIndicador.vue';
import TablaIndicador from 'dashboard/components-next/helic3/TablaIndicador.vue';
import { useIndicadoresStore } from 'dashboard/store/helic3/indicadores';
import IndicadoresAPI from 'dashboard/api/helic3/indicadores';
import { downloadBlobResponse } from 'dashboard/helper/helic3/downloadHelper';
import { formatearValor } from 'dashboard/helper/helic3/numero';
import {
  etiquetaMes,
  etiquetaTrimestre,
  nombreMes,
} from 'dashboard/helper/helic3/fecha';
import {
  armarMatriz,
  trimestreDeMes,
} from 'dashboard/helper/helic3/matrizTrimestral';

// IND-02: segunda pestaña de Indicadores. Las PQR que YA estan en el CRM
// (helic3_tickets), con el cumplimiento del plazo legal de 15 dias habiles
// que hoy no se mide en ningun lado.
//
// IND-26: "Derechos de Petición" del Dash CX -- cuenta peticiones (el filtro
// Tipo arranca en los tipos marcados como derecho de petición en el catálogo),
// tarjetas, detalle mensual con % Resp. y Total, "Peticiones por mes" con la
// línea de % respondidas, la matriz de motivos de Garantías y "Peticiones por
// motivo" en barras horizontales. Un solo año a la vez.
const { t, locale } = useI18n();
const store = useStore();
const indicadoresStore = useIndicadoresStore();

// tickets/getCatalogos ya trae tipos/motivos_pqr (el mismo catalogo que usa
// TicketsPage.vue); agents/getAgents da la lista de responsables posibles.
const catalogos = useMapGetter('tickets/getCatalogos');
const agentes = useMapGetter('agents/getAgents');
const datos = computed(() => indicadoresStore.getPqr);
const cargando = computed(() => indicadoresStore.getUIFlags.isFetchingPqr);

const ANIO_ACTUAL = new Date().getFullYear();
const MESES = Array.from({ length: 12 }, (_, i) => i + 1);
const ALTURA_GRAFICA = 240;
// clave de la barra "Sin motivo": se ve, pero no filtra
const SIN_DATO = 'sin-dato';

// D2: el alcance por defecto son los tipos marcados como derecho de petición
// en el catálogo (no un nombre en código); "Todos" en Tipo muestra el resto.
const tipoPorDefecto = computed(
  () =>
    (catalogos.value.tipos || []).find(tipo => tipo.derecho_peticion)?.id ?? ''
);
const filtrosIniciales = () => ({
  anio: ANIO_ACTUAL,
  mes: '',
  motivo_pqr_id: '',
  resultado_id: '',
  tipo_id: tipoPorDefecto.value,
  assignee_id: '',
  categoria_id: '',
});
const filtros = reactive(filtrosIniciales());

const etiquetaDeMes = periodo => etiquetaMes(periodo, locale.value);
const etiquetaDeTrimestre = periodo => etiquetaTrimestre(periodo, locale.value);
const formato = (valor, tipo) => formatearValor(valor, tipo, locale.value);

const todos = () => ({ value: '', label: t('HELIC3_INDICADORES.FILTERS.ALL') });
// Año sin "Todos", solo años con datos (los trae el servidor), como Garantías.
const anioOptions = computed(() =>
  (datos.value?.anios_disponibles || [ANIO_ACTUAL]).map(anio => ({
    value: anio,
    label: String(anio),
  }))
);
const mesOptions = computed(() => [
  todos(),
  ...MESES.map(mes => ({ value: mes, label: nombreMes(mes, locale.value) })),
]);
const opcionesDe = tipo =>
  computed(() => [
    todos(),
    ...(catalogos.value[tipo] || []).map(fila => ({
      value: fila.id,
      label: fila.nombre,
    })),
  ]);
const tipoOptions = opcionesDe('tipos');
const motivoOptions = opcionesDe('motivos_pqr');
// IND grupo B (espejo Dash CX): el filtro "respuesta" de Derechos de Petición es por el
// RESULTADO de la petición (catálogo Resultado del CRM, administrable), no por respondida/pendiente.
const resultadoOptions = opcionesDe('resultados');
const responsableOptions = computed(() => [
  todos(),
  ...agentes.value.map(agente => ({ value: agente.id, label: agente.name })),
]);

// Orden del Dash CX: Mes, Motivo y Respuesta primero; Año, Tipo y
// Responsable después.
const selectFiltrosPrincipales = computed(() => [
  {
    clave: 'mes',
    label: t('HELIC3_INDICADORES.FILTERS.MONTH'),
    opciones: mesOptions.value,
  },
  {
    clave: 'motivo_pqr_id',
    label: t('HELIC3_INDICADORES.FILTERS.MOTIVE'),
    opciones: motivoOptions.value,
  },
  {
    clave: 'resultado_id',
    label: t('HELIC3_INDICADORES.FILTERS.RESPONSE'),
    opciones: resultadoOptions.value,
  },
]);
const selectFiltrosSecundarios = computed(() => [
  {
    clave: 'anio',
    label: t('HELIC3_INDICADORES.FILTERS.YEAR'),
    opciones: anioOptions.value,
  },
  {
    clave: 'tipo_id',
    label: t('HELIC3_INDICADORES.FILTERS.TYPE'),
    opciones: tipoOptions.value,
  },
  {
    clave: 'assignee_id',
    label: t('HELIC3_INDICADORES.FILTERS.RESPONSIBLE'),
    opciones: responsableOptions.value,
  },
]);

const huboError = ref(false);

const parametrosActuales = () => {
  const params = {};
  Object.entries(filtros).forEach(([clave, valor]) => {
    if (valor !== '') params[clave] = valor;
  });
  return params;
};

const cargar = async () => {
  huboError.value = false;
  try {
    await indicadoresStore.fetchPqr(parametrosActuales());
  } catch (error) {
    huboError.value = true;
    useAlert(t('HELIC3_INDICADORES.ERROR'));
  }
};

const descargando = reactive({});
const descargarCsv = async seccion => {
  descargando[seccion] = true;
  try {
    const response = await IndicadoresAPI.pqrCsv(seccion, parametrosActuales());
    downloadBlobResponse(response, `indicadores-pqr-${seccion}.csv`);
  } catch (error) {
    useAlert(t('HELIC3_INDICADORES.DOWNLOAD_ERROR'));
  } finally {
    descargando[seccion] = false;
  }
};

// Despliegues (declarados aquí para que limpiarFiltros también los cierre).
const trimestreDetalleSeleccionado = ref(null);
const trimestreMotivoSeleccionado = ref(null);

const limpiarFiltros = () => {
  Object.assign(filtros, filtrosIniciales());
  trimestreDetalleSeleccionado.value = null;
  trimestreMotivoSeleccionado.value = null;
};

// Como en el Dash CX, un clic sobre el valor ya filtrado quita ese filtro.
const alternarFiltro = (clave, valor) => {
  if (valor === null || valor === undefined) return;
  filtros[clave] = String(filtros[clave]) === String(valor) ? '' : valor;
};

const periodoFiltrado = computed(() =>
  filtros.mes ? `${filtros.anio}-${String(filtros.mes).padStart(2, '0')}` : null
);
const seleccionarPeriodo = periodo => {
  if (periodo === periodoFiltrado.value) {
    filtros.mes = '';
    return;
  }
  const [anio, mes] = periodo.split('-');
  filtros.anio = Number(anio);
  filtros.mes = Number(mes);
};

const cargarCatalogos = async () => {
  try {
    await store.dispatch('tickets/getCatalogos');
  } catch (error) {
    // los selectores quedan vacios; cargar() sigue sin depender de esto.
  }
};

// pocas filas (GROUP BY): sin debounce ni paginacion en cliente.
watch(
  () => [
    filtros.anio,
    filtros.mes,
    filtros.tipo_id,
    filtros.categoria_id,
    filtros.motivo_pqr_id,
    filtros.assignee_id,
    filtros.resultado_id,
  ],
  cargar
);

// El tipo por defecto sale del catálogo: se espera a tenerlo para la primera
// consulta. Si cambia el filtro, la consulta la hace el watch.
onMounted(async () => {
  store.dispatch('agents/get');
  await cargarCatalogos();
  if (filtros.tipo_id === tipoPorDefecto.value) {
    cargar();
    return;
  }
  filtros.tipo_id = tipoPorDefecto.value;
});

const sinDatos = computed(
  () => !!datos.value && datos.value.kpis.radicadas === 0
);

const porcentaje = valor =>
  valor === null || valor === undefined ? null : formato(valor, 'porcentaje');

// Orden del Dash CX: Total, Respondidas, Pendientes, % Respondidas. Las del
// plazo legal (que el Dash CX no tiene) quedan en una segunda fila.
const kpiCards = computed(() => {
  const kpis = datos.value?.kpis;
  return [
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_TOTAL'),
      valor: kpis && formato(kpis.radicadas),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_TOTAL_DESC'),
      color: 'blue',
    },
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_RESPONDED'),
      valor: kpis && formato(kpis.respondidas),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_RESPONDED_DESC'),
      color: 'teal',
    },
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_PENDING'),
      valor: kpis && formato(kpis.pendientes),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_PENDING_DESC'),
      color: 'amber',
    },
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_RESPONSE_RATE'),
      valor: porcentaje(kpis?.pct_respondidas),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_RESPONSE_RATE_DESC'),
      color: 'iris',
    },
  ];
});
const kpiCardsPlazo = computed(() => {
  const kpis = datos.value?.kpis;
  return [
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_ON_TIME'),
      valor: kpis && formato(kpis.dentro_plazo),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_ON_TIME_DESC'),
      color: 'teal',
    },
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_OVERDUE'),
      valor: kpis && formato(kpis.vencidas_sin_responder),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_OVERDUE_DESC'),
      color: 'ruby',
    },
    {
      label: t('HELIC3_INDICADORES.PQR.KPI_COMPLIANCE'),
      valor: porcentaje(kpis?.pct_cumplimiento),
      descripcion: t('HELIC3_INDICADORES.PQR.KPI_COMPLIANCE_DESC'),
      color: 'slate',
    },
  ];
});

// Detalle mensual y trimestral: Mes, Total, Respondidas, Pendientes, % Resp.
// + Total. El % del Total es respondidas ÷ total del conjunto, con un
// decimal (mismo redondeo que el servidor), así coincide con la tarjeta.
const pctDe = (parte, total) =>
  total ? Math.round((parte / total) * 1000) / 10 : 0;
const columnasPeriodo = primera => [
  { clave: 'periodo', etiqueta: primera },
  {
    clave: 'cantidad',
    etiqueta: t('HELIC3_INDICADORES.PQR.TOTAL_COLUMN'),
    numerica: true,
    formato: 'numero',
    clase: 'font-medium text-n-slate-12',
  },
  {
    clave: 'respondidas',
    etiqueta: t('HELIC3_INDICADORES.PQR.KPI_RESPONDED'),
    numerica: true,
    formato: 'numero',
    clase: 'text-n-teal-11',
  },
  {
    clave: 'pendientes',
    etiqueta: t('HELIC3_INDICADORES.PQR.KPI_PENDING'),
    numerica: true,
    formato: 'numero',
    clase: 'text-n-amber-11',
  },
  {
    clave: 'pct_respondidas',
    etiqueta: t('HELIC3_INDICADORES.PQR.RESPONSE_RATE_COLUMN'),
    numerica: true,
    formato: 'porcentaje',
  },
];
const columnasMensual = computed(() =>
  columnasPeriodo(t('HELIC3_INDICADORES.FILTERS.MONTH'))
);
const columnasTrimestral = computed(() =>
  columnasPeriodo(t('HELIC3_INDICADORES.PQR.QUARTER_COLUMN'))
);
const sumar = (filas, campo) =>
  filas.reduce((suma, fila) => suma + (fila[campo] || 0), 0);
const totalPeriodo = filas => {
  const cantidad = sumar(filas, 'cantidad');
  const respondidas = sumar(filas, 'respondidas');
  return {
    periodo: t('HELIC3_INDICADORES.PQR.TOTAL_COLUMN'),
    cantidad,
    respondidas,
    pendientes: sumar(filas, 'pendientes'),
    pct_respondidas: pctDe(respondidas, cantidad),
  };
};
const totalMensual = computed(() => totalPeriodo(datos.value?.mensual || []));
const totalTrimestral = computed(() =>
  totalPeriodo(datos.value?.trimestral || [])
);

// "Peticiones por mes": barras de peticiones y línea de % respondidas (eje
// derecho hasta 100); clic en un mes lo filtra.
const graficaDe = filas => ({
  categories: filas.map(fila => fila.periodo),
  categoryLabels: filas.map(fila => etiquetaDeMes(fila.periodo)),
  barData: filas.map(fila => fila.cantidad),
  lineData: filas.map(fila => fila.pct_respondidas),
});
const graficaMensual = computed(() => graficaDe(datos.value?.mensual || []));

// Detalle trimestral con despliegue: al hundir un trimestre se ven sus meses
// en la misma gráfica, sin pedir nada al backend.
const seleccionarTrimestreDetalle = periodo => {
  trimestreDetalleSeleccionado.value =
    trimestreDetalleSeleccionado.value === periodo ? null : periodo;
};
const filaTrimestreDetalle = computed(() =>
  (datos.value?.trimestral || []).find(
    fila => fila.periodo === trimestreDetalleSeleccionado.value
  )
);
const graficaTrimestreDetalle = computed(() => {
  const periodo = trimestreDetalleSeleccionado.value;
  if (!periodo) return graficaDe([]);
  const trimestre = Number(periodo.split('-T')[1]);
  return graficaDe(
    (datos.value?.mensual || []).filter(
      fila => trimestreDeMes(fila.periodo) === trimestre
    )
  );
});
const tituloTrimestreDetalle = computed(() =>
  trimestreDetalleSeleccionado.value
    ? t('HELIC3_INDICADORES.PQR.QUARTER_DETAIL_TITLE', {
        trimestre: etiquetaDeTrimestre(trimestreDetalleSeleccionado.value),
      })
    : ''
);

// "Motivo por mes": la matriz de Garantías (IND-25). Sin trimestre abierto,
// clic en la gráfica abre el trimestre; con él abierto, filtra el motivo.
const idDeMotivo = nombre =>
  (catalogos.value.motivos_pqr || []).find(fila => fila.nombre === nombre)
    ?.id ?? null;
const matrizMotivo = computed(() =>
  armarMatriz({
    filasTrimestre: datos.value?.motivo_por_trimestre || [],
    filasMes: datos.value?.motivo_por_mes || [],
    campo: 'motivo',
    seleccionado: trimestreMotivoSeleccionado.value,
    etiquetaSinDato: t('HELIC3_INDICADORES.PQR.NO_MOTIVE'),
    etiquetaColumna: t('HELIC3_INDICADORES.PQR.MOTIVE_COLUMN'),
    etiquetaTotal: t('HELIC3_INDICADORES.PQR.TOTAL_COLUMN'),
    etiquetarMes: etiquetaDeMes,
    etiquetarTrimestre: etiquetaDeTrimestre,
    idDe: idDeMotivo,
  })
);
const alternarTrimestreMotivo = trimestre => {
  trimestreMotivoSeleccionado.value =
    trimestreMotivoSeleccionado.value === trimestre ? null : trimestre;
};
const clicGraficaMotivo = (categoria, serie) => {
  if (!trimestreMotivoSeleccionado.value) {
    alternarTrimestreMotivo(categoria);
    return;
  }
  const fila = matrizMotivo.value.filas.find(item => item.nombre === serie);
  if (fila) alternarFiltro('motivo_pqr_id', fila.valor);
};

// "Peticiones por motivo": barras horizontales; clic filtra el motivo.
const barrasMotivo = computed(() =>
  (datos.value?.por_motivo || []).map(fila => ({
    clave: fila.valor ?? SIN_DATO,
    etiqueta: fila.etiqueta ?? t('HELIC3_INDICADORES.PQR.NO_MOTIVE'),
    valor: fila.cantidad,
  }))
);
const clicBarraMotivo = clave => {
  if (clave !== SIN_DATO) alternarFiltro('motivo_pqr_id', clave);
};

// Sin catalogo asociado (tipo/responsable), etiqueta es nil -- el frontend
// decide como traducirlo (mismo patron de GarantiasTab.vue, N3 de PR #113).
// "Sin asignar" reusa la clave ya existente de TICKETS.UNASSIGNED en vez de
// inventar una nueva para el mismo concepto.
const ETIQUETA_SIN_DATO = {
  BY_TYPE: 'NO_TYPE',
  BY_CATEGORY: 'NO_CATEGORY',
  BY_RESULT: 'NO_RESULT',
};
const etiquetaDe = (seccionTitulo, etiqueta) => {
  if (etiqueta !== null && etiqueta !== undefined) return etiqueta;
  if (seccionTitulo === 'BY_RESPONSIBLE') return t('TICKETS.UNASSIGNED');
  const clave = ETIQUETA_SIN_DATO[seccionTitulo];
  return clave ? t(`HELIC3_INDICADORES.PQR.${clave}`) : etiqueta;
};
</script>

<template>
  <div class="flex flex-col gap-6">
    <!-- Filtros -->
    <div class="p-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1">
      <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
        <div
          v-for="filtro in selectFiltrosPrincipales"
          :key="filtro.clave"
          class="min-w-0 space-y-1.5"
        >
          <label class="block text-xs font-medium text-n-slate-11">
            {{ filtro.label }}
          </label>
          <Select
            v-model="filtros[filtro.clave]"
            :options="filtro.opciones"
            :aria-label="filtro.label"
          />
        </div>
      </div>
      <div class="grid gap-3 mt-3 md:grid-cols-[1fr_1fr_1fr_auto] md:items-end">
        <div
          v-for="filtro in selectFiltrosSecundarios"
          :key="filtro.clave"
          class="min-w-0 space-y-1.5"
        >
          <label class="block text-xs font-medium text-n-slate-11">
            {{ filtro.label }}
          </label>
          <Select
            v-model="filtros[filtro.clave]"
            :options="filtro.opciones"
            :aria-label="filtro.label"
          />
        </div>
        <Button
          :label="t('HELIC3_INDICADORES.FILTERS.CLEAR')"
          icon="i-lucide-rotate-ccw"
          variant="outline"
          color="slate"
          size="sm"
          @click="limpiarFiltros"
        />
      </div>
    </div>

    <div v-if="cargando && !datos" class="flex justify-center py-12">
      <Spinner :size="32" />
    </div>

    <div
      v-else-if="huboError"
      class="py-12 text-sm text-center text-n-slate-11"
    >
      <p class="mb-3">{{ t('HELIC3_INDICADORES.ERROR') }}</p>
      <Button
        :label="t('HELIC3_INDICADORES.RETRY')"
        variant="outline"
        color="slate"
        size="sm"
        @click="cargar"
      />
    </div>

    <template v-else-if="datos">
      <p v-if="sinDatos" class="py-12 text-sm text-center text-n-slate-11">
        {{ t('HELIC3_INDICADORES.EMPTY') }}
      </p>

      <template v-else>
        <!-- Tarjetas en el orden del Dash CX; el plazo legal en una segunda fila -->
        <div class="flex flex-col gap-3">
          <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
            <KpiCard
              v-for="tarjeta in kpiCards"
              :key="tarjeta.label"
              v-bind="tarjeta"
            />
          </div>
          <p
            class="text-xs font-semibold tracking-wide uppercase text-n-slate-11"
          >
            {{ t('HELIC3_INDICADORES.PQR.LEGAL_TERM') }}
          </p>
          <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
            <KpiCard
              v-for="tarjeta in kpiCardsPlazo"
              :key="tarjeta.label"
              v-bind="tarjeta"
            />
          </div>
        </div>

        <!-- Detalle mensual + "Peticiones por mes" -->
        <div class="grid grid-cols-1 gap-3 xl:grid-cols-[1.4fr_1fr]">
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.PQR.MONTHLY')"
            :subtitulo="t('HELIC3_INDICADORES.PQR.MONTHLY_SUBTITLE')"
          >
            <template #acciones>
              <Button
                v-if="filtros.mes"
                icon="i-lucide-arrow-left"
                :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="filtros.mes = ''"
              />
              <Button
                icon="i-lucide-download"
                variant="ghost"
                color="slate"
                size="xs"
                :is-loading="descargando.mensual"
                :title="t('HELIC3_INDICADORES.DOWNLOAD')"
                @click="descargarCsv('mensual')"
              />
            </template>
            <TablaIndicador
              :columnas="columnasMensual"
              :filas="datos.mensual"
              :total="totalMensual"
              clave-fila="periodo"
            >
              <template #celda-periodo="{ fila }">
                <button
                  type="button"
                  class="hover:text-n-brand"
                  :class="
                    periodoFiltrado === fila.periodo
                      ? 'text-n-brand font-medium'
                      : 'text-n-slate-11'
                  "
                  @click="seleccionarPeriodo(fila.periodo)"
                >
                  {{ etiquetaDeMes(fila.periodo) }}
                </button>
              </template>
            </TablaIndicador>
          </BloqueIndicador>
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.PQR.MONTHLY_CHART')"
            :subtitulo="t('HELIC3_INDICADORES.PQR.MONTHLY_CHART_SUBTITLE')"
          >
            <ComboBarLineChart
              v-if="datos.mensual.length"
              v-bind="graficaMensual"
              :bar-label="t('HELIC3_INDICADORES.PQR.COUNT')"
              :bar-axis-title="t('HELIC3_INDICADORES.PQR.AXIS_COUNT')"
              :line-label="t('HELIC3_INDICADORES.PQR.RESPONDED_RATE')"
              :line-axis-title="t('HELIC3_INDICADORES.PQR.AXIS_RESPONDED')"
              :line-max="100"
              :selected-category="periodoFiltrado"
              :height="ALTURA_GRAFICA"
              :aria-label="t('HELIC3_INDICADORES.PQR.MONTHLY_CHART')"
              @select-category="seleccionarPeriodo"
            />
          </BloqueIndicador>
        </div>

        <!-- Detalle trimestral (el CRM lo tiene y el Dash CX no: se queda) -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.PQR.QUARTERLY')"
          :subtitulo="t('HELIC3_INDICADORES.PQR.QUARTERLY_SUBTITLE')"
        >
          <template #acciones>
            <Button
              icon="i-lucide-download"
              variant="ghost"
              color="slate"
              size="xs"
              :is-loading="descargando.trimestral"
              :title="t('HELIC3_INDICADORES.DOWNLOAD')"
              @click="descargarCsv('trimestral')"
            />
          </template>
          <TablaIndicador
            :columnas="columnasTrimestral"
            :filas="datos.trimestral"
            :total="totalTrimestral"
            clave-fila="periodo"
          >
            <template #celda-periodo="{ fila }">
              <button
                type="button"
                class="hover:text-n-brand"
                :class="
                  trimestreDetalleSeleccionado === fila.periodo
                    ? 'text-n-brand font-medium'
                    : 'text-n-slate-11'
                "
                @click="seleccionarTrimestreDetalle(fila.periodo)"
              >
                {{ etiquetaDeTrimestre(fila.periodo) }}
              </button>
            </template>
          </TablaIndicador>

          <div
            v-if="trimestreDetalleSeleccionado && filaTrimestreDetalle"
            class="p-4 mt-4 rounded-xl bg-n-solid-2"
          >
            <div class="flex items-start justify-between gap-3">
              <p class="text-sm font-medium text-n-slate-12">
                {{ tituloTrimestreDetalle }}
              </p>
              <Button
                icon="i-lucide-x"
                variant="ghost"
                color="slate"
                size="xs"
                @click="trimestreDetalleSeleccionado = null"
              />
            </div>
            <ComboBarLineChart
              v-if="graficaTrimestreDetalle.categories.length"
              class="mt-4"
              v-bind="graficaTrimestreDetalle"
              :bar-label="t('HELIC3_INDICADORES.PQR.COUNT')"
              :bar-axis-title="t('HELIC3_INDICADORES.PQR.AXIS_COUNT')"
              :line-label="t('HELIC3_INDICADORES.PQR.RESPONDED_RATE')"
              :line-axis-title="t('HELIC3_INDICADORES.PQR.AXIS_RESPONDED')"
              :line-max="100"
              :selected-category="periodoFiltrado"
              :height="180"
              :aria-label="tituloTrimestreDetalle"
              @select-category="seleccionarPeriodo"
            />
          </div>
        </BloqueIndicador>

        <!-- "Motivo por mes": matriz por trimestre con despliegue (IND-25) -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.PQR.MOTIVE_QUARTER')"
          :subtitulo="t('HELIC3_INDICADORES.PQR.MOTIVE_QUARTER_SUBTITLE')"
        >
          <template #acciones>
            <Button
              v-if="trimestreMotivoSeleccionado"
              icon="i-lucide-arrow-left"
              :label="t('HELIC3_INDICADORES.PQR.BACK_TO_QUARTERS')"
              variant="ghost"
              color="slate"
              size="xs"
              @click="alternarTrimestreMotivo(trimestreMotivoSeleccionado)"
            />
            <Button
              v-if="filtros.motivo_pqr_id"
              icon="i-lucide-x"
              :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
              variant="ghost"
              color="slate"
              size="xs"
              @click="filtros.motivo_pqr_id = ''"
            />
            <Button
              icon="i-lucide-download"
              variant="ghost"
              color="slate"
              size="xs"
              :is-loading="descargando.motivo_por_trimestre"
              :title="t('HELIC3_INDICADORES.DOWNLOAD')"
              @click="descargarCsv('motivo_por_trimestre')"
            />
          </template>
          <div class="grid grid-cols-1 gap-3 xl:grid-cols-[1.4fr_1fr]">
            <TablaIndicador
              :columnas="matrizMotivo.columnas"
              :filas="matrizMotivo.filas"
              :total="matrizMotivo.total"
              clave-fila="nombre"
            >
              <template
                v-for="categoria in trimestreMotivoSeleccionado
                  ? []
                  : matrizMotivo.categorias"
                :key="categoria"
                #[`encabezado-${categoria}`]="{ columna }"
              >
                <button
                  type="button"
                  class="inline-flex items-center gap-1 hover:text-n-brand"
                  data-testid="abrir-trimestre"
                  @click="alternarTrimestreMotivo(categoria)"
                >
                  {{ columna.etiqueta }}
                  <span class="i-lucide-chevron-down size-3" />
                </button>
              </template>
            </TablaIndicador>
            <div class="min-w-0">
              <MultiSeriesBarChart
                :categories="matrizMotivo.categorias"
                :category-labels="matrizMotivo.etiquetasCategoria"
                :series="matrizMotivo.series"
                :selected-category="trimestreMotivoSeleccionado"
                :aria-label="t('HELIC3_INDICADORES.PQR.MOTIVE_QUARTER')"
                @select-category="clicGraficaMotivo"
              />
            </div>
          </div>
        </BloqueIndicador>

        <!-- "Peticiones por motivo": barras horizontales -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.PQR.MOTIVE_CHART')"
          :subtitulo="t('HELIC3_INDICADORES.PQR.MOTIVE_SUBTITLE')"
        >
          <template #acciones>
            <Button
              icon="i-lucide-download"
              variant="ghost"
              color="slate"
              size="xs"
              :is-loading="descargando.por_motivo"
              :title="t('HELIC3_INDICADORES.DOWNLOAD')"
              @click="descargarCsv('por_motivo')"
            />
          </template>
          <HorizontalBarChart
            v-if="barrasMotivo.length"
            :items="barrasMotivo"
            :value-label="t('HELIC3_INDICADORES.PQR.COUNT')"
            :selected="filtros.motivo_pqr_id || null"
            :aria-label="t('HELIC3_INDICADORES.PQR.MOTIVE_CHART')"
            @select="clicBarraMotivo"
          />
          <p v-else class="py-8 text-sm text-center text-n-slate-11">
            {{ t('HELIC3_INDICADORES.EMPTY') }}
          </p>
        </BloqueIndicador>

        <!-- Desgloses del CRM (el Dash CX no los tiene: se quedan) -->
        <div class="grid grid-cols-1 gap-3 lg:grid-cols-2">
          <table
            v-for="seccion in [
              {
                titulo: 'BY_TYPE',
                clave: 'por_tipo',
                filtro: 'tipo_id',
                filas: datos.por_tipo,
              },
              {
                titulo: 'BY_CATEGORY',
                clave: 'por_categoria',
                filtro: 'categoria_id',
                filas: datos.por_categoria,
              },
              {
                titulo: 'BY_RESULT',
                clave: 'por_resultado',
                filtro: 'resultado_id',
                filas: datos.por_resultado,
              },
              {
                titulo: 'BY_RESPONSIBLE',
                clave: 'por_responsable',
                filtro: 'assignee_id',
                filas: datos.por_responsable,
              },
            ]"
            :key="seccion.titulo"
            class="w-full text-sm rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
          >
            <caption class="p-3 caption-top">
              <div class="flex items-center justify-between">
                <span class="font-semibold text-left text-n-slate-12">
                  {{ t(`HELIC3_INDICADORES.PQR.${seccion.titulo}`) }}
                </span>
                <div class="flex items-center gap-1">
                  <Button
                    v-if="filtros[seccion.filtro]"
                    icon="i-lucide-arrow-left"
                    :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                    variant="ghost"
                    color="slate"
                    size="xs"
                    @click="filtros[seccion.filtro] = ''"
                  />
                  <Button
                    icon="i-lucide-download"
                    variant="ghost"
                    color="slate"
                    size="xs"
                    :is-loading="descargando[seccion.clave]"
                    :title="t('HELIC3_INDICADORES.DOWNLOAD')"
                    @click="descargarCsv(seccion.clave)"
                  />
                </div>
              </div>
            </caption>
            <tbody>
              <tr
                v-for="fila in seccion.filas"
                :key="fila.etiqueta"
                class="border-t border-n-weak"
              >
                <td class="px-3 py-2 text-n-slate-11">
                  <button
                    v-if="fila.valor"
                    type="button"
                    class="text-start hover:text-n-blue-11"
                    :class="
                      String(filtros[seccion.filtro]) === String(fila.valor)
                        ? 'text-n-blue-11 font-medium'
                        : ''
                    "
                    @click="alternarFiltro(seccion.filtro, fila.valor)"
                  >
                    {{ etiquetaDe(seccion.titulo, fila.etiqueta) }}
                  </button>
                  <template v-else>
                    {{ etiquetaDe(seccion.titulo, fila.etiqueta) }}
                  </template>
                </td>
                <td
                  class="px-3 py-2 font-medium text-right tabular-nums text-n-slate-12"
                >
                  {{ fila.cantidad }}
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </template>
    </template>
  </div>
</template>

<style scoped>
/* Mismo ajuste de GarantiasTab.vue (revision de Jhan, PR #123): Select.vue es
   upstream puro, no se toca. El ancho se fuerza desde la pagina. */
:deep(.w-fit.relative),
:deep(.w-fit.relative select) {
  width: 100%;
}
</style>
