<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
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
import { armarMatriz } from 'dashboard/helper/helic3/matrizTrimestral';

// IND-28: pestaña Devoluciones del Dash CX, sobre el Excel de devoluciones de
// dinero que se sube en Carga de datos (IND-27). Los expedientes de devolución
// del CRM ya no la alimentan (D5). Tarjetas, devoluciones y valor por mes, por
// tienda (con la facturación de las facturas cargadas), resumen y matriz por
// motivo. Un solo año a la vez; un clic sobre lo ya filtrado quita el filtro.
const { t, locale } = useI18n();
const indicadoresStore = useIndicadoresStore();

const datos = computed(() => indicadoresStore.getDevoluciones);
const cargando = computed(
  () => indicadoresStore.getUIFlags.isFetchingDevoluciones
);

const ANIO_ACTUAL = new Date().getFullYear();
const MESES = Array.from({ length: 12 }, (_, i) => i + 1);
const ALTURA_GRAFICA = 240;
// clave de la barra "Sin tienda"/"Sin motivo": se ve, pero no filtra
const SIN_DATO = 'sin-dato';

const filtrosIniciales = () => ({
  anio: ANIO_ACTUAL,
  mes_devolucion: '',
  mes_facturacion: '',
  tienda: '',
  motivo: '',
});
const filtros = reactive(filtrosIniciales());

const etiquetaDeMes = periodo => etiquetaMes(periodo, locale.value);
const etiquetaDeTrimestre = periodo => etiquetaTrimestre(periodo, locale.value);
const formato = (valor, tipo) => formatearValor(valor, tipo, locale.value);

const todos = () => ({ value: '', label: t('HELIC3_INDICADORES.FILTERS.ALL') });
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
// Tienda y motivo: solo los valores con devoluciones en el año (los trae el
// servidor), como el Dash CX.
const opcionesDe = clave =>
  computed(() => [
    todos(),
    ...(datos.value?.opciones?.[clave] || []).map(valor => ({
      value: valor,
      label: valor,
    })),
  ]);
const tiendaOptions = opcionesDe('tiendas');
const motivoOptions = opcionesDe('motivos');

const selectFiltrosPrincipales = computed(() => [
  {
    clave: 'mes_devolucion',
    label: t('HELIC3_INDICADORES.FILTERS.RETURN_MONTH'),
    opciones: mesOptions.value,
  },
  {
    clave: 'mes_facturacion',
    label: t('HELIC3_INDICADORES.FILTERS.BILLING_MONTH'),
    opciones: mesOptions.value,
  },
  {
    clave: 'tienda',
    label: t('HELIC3_INDICADORES.FILTERS.STORE'),
    opciones: tiendaOptions.value,
  },
  {
    clave: 'motivo',
    label: t('HELIC3_INDICADORES.FILTERS.MOTIVE'),
    opciones: motivoOptions.value,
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
    await indicadoresStore.fetchDevoluciones(parametrosActuales());
  } catch (error) {
    huboError.value = true;
    useAlert(t('HELIC3_INDICADORES.ERROR'));
  }
};

const descargando = reactive({});
const descargarCsv = async seccion => {
  descargando[seccion] = true;
  try {
    const response = await IndicadoresAPI.devolucionesCsv(
      seccion,
      parametrosActuales()
    );
    downloadBlobResponse(response, `indicadores-devoluciones-${seccion}.csv`);
  } catch (error) {
    useAlert(t('HELIC3_INDICADORES.DOWNLOAD_ERROR'));
  } finally {
    descargando[seccion] = false;
  }
};

const trimestreMotivoSeleccionado = ref(null);

const limpiarFiltros = () => {
  Object.assign(filtros, filtrosIniciales());
  trimestreMotivoSeleccionado.value = null;
};

const alternarFiltro = (clave, valor) => {
  if (valor === null || valor === undefined || valor === SIN_DATO) return;
  filtros[clave] = String(filtros[clave]) === String(valor) ? '' : valor;
};

// Las filas traen 'YYYY-MM'; el filtro es el número del mes.
const periodoFiltrado = computed(() =>
  filtros.mes_devolucion
    ? `${filtros.anio}-${String(filtros.mes_devolucion).padStart(2, '0')}`
    : null
);
const seleccionarPeriodo = periodo => {
  alternarFiltro('mes_devolucion', Number(periodo.split('-')[1]));
};

watch(
  () => [
    filtros.anio,
    filtros.mes_devolucion,
    filtros.mes_facturacion,
    filtros.tienda,
    filtros.motivo,
  ],
  cargar
);
onMounted(cargar);

const sinDatos = computed(
  () => !!datos.value && datos.value.kpis.devoluciones === 0
);

const kpiCards = computed(() => {
  const kpis = datos.value?.kpis;
  return [
    {
      label: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_TOTAL'),
      valor: kpis && formato(kpis.devoluciones),
      descripcion: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_TOTAL_DESC'),
      color: 'blue',
    },
    {
      label: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_VALUE'),
      valor: kpis && formato(kpis.valor_total, 'moneda'),
      descripcion: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_VALUE_DESC'),
      color: 'ruby',
    },
    {
      label: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_AVERAGE'),
      valor: kpis && formato(kpis.promedio, 'moneda'),
      descripcion: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_AVERAGE_DESC'),
      color: 'amber',
    },
    {
      label: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_STORES'),
      valor: kpis && formato(kpis.tiendas_afectadas),
      descripcion: t('HELIC3_INDICADORES.DEVOLUCIONES.KPI_STORES_DESC'),
      color: 'iris',
    },
  ];
});

// Mismo redondeo que el servidor (dos decimales); sin base, "—".
const pctDe = (parte, total) =>
  total ? Math.round((parte / total) * 10000) / 100 : null;
const sumar = (filas, campo) =>
  filas.reduce((suma, fila) => suma + (fila[campo] || 0), 0);

const columna = (clave, etiqueta, extra = {}) => ({
  clave,
  etiqueta,
  numerica: true,
  ...extra,
});
const columnasValores = () => [
  columna('cantidad', t('HELIC3_INDICADORES.DEVOLUCIONES.COUNT'), {
    formato: 'numero',
    clase: 'font-medium text-n-slate-12',
  }),
  columna('valor_facturacion', t('HELIC3_INDICADORES.DEVOLUCIONES.BILLED'), {
    formato: 'moneda',
    guionSiNulo: true,
  }),
  columna('valor_devuelto', t('HELIC3_INDICADORES.DEVOLUCIONES.RETURNED'), {
    formato: 'moneda',
    clase: 'text-n-ruby-11',
  }),
  columna(
    'pct_dev_fact',
    t('HELIC3_INDICADORES.DEVOLUCIONES.PCT_RETURNED_BILLED'),
    {
      formato: 'porcentaje',
      guionSiNulo: true,
    }
  ),
];

// "Devoluciones por mes": Mes, Devoluciones, Valor facturación, Valor
// devuelto, % Dev./Fact., Promedio + Total.
const columnasMensual = computed(() => [
  { clave: 'periodo', etiqueta: t('HELIC3_INDICADORES.FILTERS.MONTH') },
  ...columnasValores(),
  columna('promedio', t('HELIC3_INDICADORES.DEVOLUCIONES.AVERAGE'), {
    formato: 'moneda',
  }),
]);
const totalMensual = computed(() => {
  const filas = datos.value?.mensual || [];
  const cantidad = sumar(filas, 'cantidad');
  const facturado = sumar(filas, 'valor_facturacion');
  const devuelto = sumar(filas, 'valor_devuelto');
  return {
    periodo: t('HELIC3_INDICADORES.DEVOLUCIONES.TOTAL_COLUMN'),
    cantidad,
    valor_facturacion: facturado,
    valor_devuelto: devuelto,
    pct_dev_fact: pctDe(devuelto, facturado),
    promedio: cantidad ? devuelto / cantidad : 0,
  };
});

// "Valor devuelto por mes": barras en pesos; clic filtra el mes.
const graficaMensual = computed(() => {
  const filas = datos.value?.mensual || [];
  return {
    categories: filas.map(fila => fila.periodo),
    categoryLabels: filas.map(fila => etiquetaDeMes(fila.periodo)),
    series: [
      {
        nombre: t('HELIC3_INDICADORES.DEVOLUCIONES.RETURNED'),
        valores: filas.map(fila => fila.valor_devuelto),
      },
    ],
  };
});

// "Por tienda": + % Part. Dev.; orden por valor devuelto, "Sin tienda" incluida.
const etiquetaTienda = fila =>
  fila.etiqueta ?? t('HELIC3_INDICADORES.DEVOLUCIONES.NO_STORE');
const columnasTienda = computed(() => [
  {
    clave: 'etiqueta',
    etiqueta: t('HELIC3_INDICADORES.DEVOLUCIONES.STORE_COLUMN'),
  },
  ...columnasValores(),
  columna('pct_participacion', t('HELIC3_INDICADORES.DEVOLUCIONES.PCT_SHARE'), {
    formato: 'porcentaje',
  }),
]);
const totalTienda = computed(() => {
  const filas = datos.value?.por_tienda || [];
  const facturado = sumar(filas, 'valor_facturacion');
  const devuelto = sumar(filas, 'valor_devuelto');
  return {
    etiqueta: t('HELIC3_INDICADORES.DEVOLUCIONES.TOTAL_COLUMN'),
    cantidad: sumar(filas, 'cantidad'),
    valor_facturacion: facturado,
    valor_devuelto: devuelto,
    pct_dev_fact: pctDe(devuelto, facturado),
    pct_participacion: filas.length ? 100 : 0,
  };
});
const barrasTienda = computed(() =>
  (datos.value?.por_tienda || []).map(fila => ({
    clave: fila.valor ?? SIN_DATO,
    etiqueta: etiquetaTienda(fila),
    valor: fila.valor_devuelto,
  }))
);

// "Resumen por motivo": Motivo, Cantidad, Valor total, % del total.
const etiquetaMotivo = fila =>
  fila.etiqueta ?? t('HELIC3_INDICADORES.DEVOLUCIONES.NO_MOTIVE');
const columnasMotivo = computed(() => [
  {
    clave: 'etiqueta',
    etiqueta: t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_COLUMN'),
  },
  columna('cantidad', t('HELIC3_INDICADORES.DEVOLUCIONES.QUANTITY'), {
    formato: 'numero',
    clase: 'font-medium text-n-slate-12',
  }),
  columna('valor_total', t('HELIC3_INDICADORES.DEVOLUCIONES.TOTAL_VALUE'), {
    formato: 'moneda',
  }),
  columna('pct_total', t('HELIC3_INDICADORES.DEVOLUCIONES.PCT_TOTAL'), {
    formato: 'porcentaje',
  }),
]);
const totalMotivo = computed(() => {
  const filas = datos.value?.por_motivo || [];
  return {
    etiqueta: t('HELIC3_INDICADORES.DEVOLUCIONES.TOTAL_COLUMN'),
    cantidad: sumar(filas, 'cantidad'),
    valor_total: sumar(filas, 'valor_total'),
    pct_total: filas.length ? 100 : 0,
  };
});
const barrasMotivo = computed(() =>
  (datos.value?.por_motivo || [])
    .map(fila => ({
      clave: fila.valor ?? SIN_DATO,
      etiqueta: etiquetaMotivo(fila),
      valor: fila.cantidad,
    }))
    .sort((a, b) => b.valor - a.valor)
);

// "Motivo por mes": la matriz de Garantías (IND-25). El motivo es texto del
// Excel: el nombre es a la vez el valor del filtro.
const matrizMotivo = computed(() =>
  armarMatriz({
    filasTrimestre: datos.value?.motivo_por_trimestre || [],
    filasMes: datos.value?.motivo_por_mes || [],
    campo: 'motivo',
    seleccionado: trimestreMotivoSeleccionado.value,
    etiquetaSinDato: t('HELIC3_INDICADORES.DEVOLUCIONES.NO_MOTIVE'),
    etiquetaColumna: t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_COLUMN'),
    etiquetaTotal: t('HELIC3_INDICADORES.DEVOLUCIONES.TOTAL_COLUMN'),
    etiquetarMes: etiquetaDeMes,
    etiquetarTrimestre: etiquetaDeTrimestre,
    idDe: nombre => nombre,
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
  if (fila) alternarFiltro('motivo', fila.valor);
};

// Celda de la primera columna que filtra al hacer clic ("Sin ..." no filtra).
const claseFiltro = activo =>
  activo ? 'text-n-brand font-medium' : 'text-n-slate-11';
</script>

<template>
  <div class="flex flex-col gap-6">
    <!-- Filtros -->
    <div class="p-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1">
      <div class="grid grid-cols-1 gap-3 md:grid-cols-4">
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
        <div class="min-w-0 space-y-1.5">
          <label class="block text-xs font-medium text-n-slate-11">
            {{ t('HELIC3_INDICADORES.FILTERS.YEAR') }}
          </label>
          <Select
            v-model="filtros.anio"
            :options="anioOptions"
            :aria-label="t('HELIC3_INDICADORES.FILTERS.YEAR')"
          />
        </div>
        <Button
          class="md:col-start-4"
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
        {{ t('HELIC3_INDICADORES.DEVOLUCIONES.EMPTY') }}
      </p>

      <template v-else>
        <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
          <KpiCard
            v-for="tarjeta in kpiCards"
            :key="tarjeta.label"
            v-bind="tarjeta"
          />
        </div>

        <!-- "Devoluciones por mes" + "Valor devuelto por mes" -->
        <div class="grid grid-cols-1 gap-3 2xl:grid-cols-[1.6fr_1fr]">
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.MONTHLY')"
            :subtitulo="t('HELIC3_INDICADORES.DEVOLUCIONES.MONTHLY_SUBTITLE')"
          >
            <template #acciones>
              <Button
                v-if="filtros.mes_devolucion"
                icon="i-lucide-arrow-left"
                :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="filtros.mes_devolucion = ''"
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
                  :class="claseFiltro(periodoFiltrado === fila.periodo)"
                  @click="seleccionarPeriodo(fila.periodo)"
                >
                  {{ etiquetaDeMes(fila.periodo) }}
                </button>
              </template>
            </TablaIndicador>
          </BloqueIndicador>
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.MONTHLY_CHART')"
            :subtitulo="
              t('HELIC3_INDICADORES.DEVOLUCIONES.MONTHLY_CHART_SUBTITLE')
            "
          >
            <MultiSeriesBarChart
              v-bind="graficaMensual"
              format="moneda"
              :selected-category="periodoFiltrado"
              :height="ALTURA_GRAFICA"
              :aria-label="t('HELIC3_INDICADORES.DEVOLUCIONES.MONTHLY_CHART')"
              @select-category="seleccionarPeriodo"
            />
          </BloqueIndicador>
        </div>

        <!-- "Por tienda" + "Valor por tienda" -->
        <div class="grid grid-cols-1 gap-3 2xl:grid-cols-[1.6fr_1fr]">
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.BY_STORE')"
            :subtitulo="t('HELIC3_INDICADORES.DEVOLUCIONES.BY_STORE_SUBTITLE')"
          >
            <template #acciones>
              <Button
                v-if="filtros.tienda"
                icon="i-lucide-arrow-left"
                :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="filtros.tienda = ''"
              />
              <Button
                icon="i-lucide-download"
                variant="ghost"
                color="slate"
                size="xs"
                :is-loading="descargando.por_tienda"
                :title="t('HELIC3_INDICADORES.DOWNLOAD')"
                @click="descargarCsv('por_tienda')"
              />
            </template>
            <TablaIndicador
              :columnas="columnasTienda"
              :filas="datos.por_tienda"
              :total="totalTienda"
              :clave-fila="fila => fila.valor ?? SIN_DATO"
            >
              <template #celda-etiqueta="{ fila }">
                <button
                  v-if="fila.valor"
                  type="button"
                  class="text-start hover:text-n-brand"
                  :class="claseFiltro(filtros.tienda === fila.valor)"
                  @click="alternarFiltro('tienda', fila.valor)"
                >
                  {{ fila.etiqueta }}
                </button>
                <template v-else>{{ etiquetaTienda(fila) }}</template>
              </template>
            </TablaIndicador>
          </BloqueIndicador>
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.STORE_CHART')"
            :subtitulo="
              t('HELIC3_INDICADORES.DEVOLUCIONES.STORE_CHART_SUBTITLE')
            "
          >
            <HorizontalBarChart
              :items="barrasTienda"
              format="moneda"
              :value-label="t('HELIC3_INDICADORES.DEVOLUCIONES.RETURNED')"
              :selected="filtros.tienda || null"
              :aria-label="t('HELIC3_INDICADORES.DEVOLUCIONES.STORE_CHART')"
              @select="clave => alternarFiltro('tienda', clave)"
            />
          </BloqueIndicador>
        </div>

        <!-- "Resumen por motivo" -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.BY_MOTIVE')"
        >
          <template #acciones>
            <Button
              v-if="filtros.motivo"
              icon="i-lucide-arrow-left"
              :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
              variant="ghost"
              color="slate"
              size="xs"
              @click="filtros.motivo = ''"
            />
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
          <TablaIndicador
            :columnas="columnasMotivo"
            :filas="datos.por_motivo"
            :total="totalMotivo"
            :clave-fila="fila => fila.valor ?? SIN_DATO"
          >
            <template #celda-etiqueta="{ fila }">
              <button
                v-if="fila.valor"
                type="button"
                class="text-start hover:text-n-brand"
                :class="claseFiltro(filtros.motivo === fila.valor)"
                @click="alternarFiltro('motivo', fila.valor)"
              >
                {{ fila.etiqueta }}
              </button>
              <template v-else>{{ etiquetaMotivo(fila) }}</template>
            </template>
          </TablaIndicador>
        </BloqueIndicador>

        <!-- "Motivo por mes": matriz por trimestre con despliegue (IND-25) -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_QUARTER')"
          :subtitulo="
            t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_QUARTER_SUBTITLE')
          "
        >
          <template #acciones>
            <Button
              v-if="trimestreMotivoSeleccionado"
              icon="i-lucide-arrow-left"
              :label="t('HELIC3_INDICADORES.DEVOLUCIONES.BACK_TO_QUARTERS')"
              variant="ghost"
              color="slate"
              size="xs"
              @click="alternarTrimestreMotivo(trimestreMotivoSeleccionado)"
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
          <div class="grid grid-cols-1 gap-3 2xl:grid-cols-[1.6fr_1fr]">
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
                #[`encabezado-${categoria}`]="{ columna: encabezado }"
              >
                <button
                  type="button"
                  class="inline-flex items-center gap-1 hover:text-n-brand"
                  data-testid="abrir-trimestre"
                  @click="alternarTrimestreMotivo(categoria)"
                >
                  {{ encabezado.etiqueta }}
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
                :aria-label="
                  t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_QUARTER')
                "
                @select-category="clicGraficaMotivo"
              />
            </div>
          </div>
        </BloqueIndicador>

        <!-- "Devoluciones por motivo": barras horizontales -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_CHART')"
          :subtitulo="
            t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_CHART_SUBTITLE')
          "
        >
          <HorizontalBarChart
            :items="barrasMotivo"
            :value-label="t('HELIC3_INDICADORES.DEVOLUCIONES.COUNT')"
            :selected="filtros.motivo || null"
            :aria-label="t('HELIC3_INDICADORES.DEVOLUCIONES.MOTIVE_CHART')"
            @select="clave => alternarFiltro('motivo', clave)"
          />
        </BloqueIndicador>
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
