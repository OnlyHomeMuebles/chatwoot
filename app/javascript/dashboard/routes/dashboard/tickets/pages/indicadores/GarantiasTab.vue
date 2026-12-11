<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Select from 'dashboard/components-next/select/Select.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ComboBarLineChart from 'dashboard/components-next/helic3/ComboBarLineChart.vue';
import MultiSeriesBarChart from 'dashboard/components-next/helic3/MultiSeriesBarChart.vue';
import HorizontalBarChart from 'dashboard/components-next/helic3/HorizontalBarChart.vue';
import KpiCard from 'dashboard/components-next/helic3/KpiCard.vue';
import BloqueIndicador from 'dashboard/components-next/helic3/BloqueIndicador.vue';
import TablaIndicador from 'dashboard/components-next/helic3/TablaIndicador.vue';
import EstadoSincronizacion from 'dashboard/components-next/helic3/EstadoSincronizacion.vue';
import DetalleProductoModal from './DetalleProductoModal.vue';
import { useIndicadoresStore } from 'dashboard/store/helic3/indicadores';
import IndicadoresAPI from 'dashboard/api/helic3/indicadores';
import { downloadBlobResponse } from 'dashboard/helper/helic3/downloadHelper';
import { formatearValor } from 'dashboard/helper/helic3/numero';
import {
  etiquetaMes,
  etiquetaTrimestre,
  nombreMes,
} from 'dashboard/helper/helic3/fecha';

// IND-01: primera pestaña de Indicadores. Garantías que YA están en el CRM,
// con filtros resueltos en el servidor (GET helic3/indicadores/garantias).
// Nº de facturas, ratio y subtotal llegan con IND-03; histórico con IND-04.
//
// IND-21: base visual del Dash CX -- tarjetas con borde de color, bloques con
// título, filas Total, meses por nombre y trimestres "T1 (Ene–Mar)", gráficas
// con tooltip propio que responden al clic, y estado de sincronización.
const { t, locale } = useI18n();
const route = useRoute();
const store = useStore();
const indicadoresStore = useIndicadoresStore();

// tickets/getCatalogos ya trae coberturas_ciudad/motivos_garantia/detalles_tipificados
// (GAR-05) y procesos_garantia (sumado en este mismo ticket); un solo fetch,
// cacheado por sesión, sin duplicar la llamada que ya hace TicketsPage.
const catalogos = useMapGetter('tickets/getCatalogos');
const datos = computed(() => indicadoresStore.getGarantias);
const cargando = computed(
  () => indicadoresStore.getUIFlags.isFetchingGarantias
);

// IND-22: un solo año a la vez, por defecto el actual (como el servidor).
const ANIO_ACTUAL = new Date().getFullYear();
const MESES = Array.from({ length: 12 }, (_, i) => i + 1);
const TRIMESTRES = ['T1', 'T2', 'T3', 'T4'];
const ALTURA_GRAFICA = 240;
// clave de la fila sin tienda: se ve y se despliega, pero no filtra
const SIN_TIENDA = 'sin-tienda';

const FILTROS_INICIALES = {
  anio: ANIO_ACTUAL,
  mes: '',
  centro_operacion: '',
  motivo_garantia_id: '',
  estado: '',
  detalle_tipificado_id: '',
  proceso_id: '',
  producto: '',
};
const filtros = reactive({ ...FILTROS_INICIALES });

const todos = () => ({ value: '', label: t('HELIC3_INDICADORES.FILTERS.ALL') });
// IND-22: Año sin "Todos", solo años con datos (los trae el servidor).
const anioOptions = computed(() =>
  (datos.value?.anios_disponibles || [ANIO_ACTUAL]).map(anio => ({
    value: anio,
    label: String(anio),
  }))
);
// "Etapa" del Dash CX: Solucionada / En gestión (el filtro por proceso sigue,
// ahora con el nombre "Proceso").
const estadoOptions = computed(() => [
  todos(),
  {
    value: 'solucionada',
    label: t('HELIC3_INDICADORES.GARANTIAS.CASES.STAGE_SOLUCIONADA'),
  },
  {
    value: 'en_gestion',
    label: t('HELIC3_INDICADORES.GARANTIAS.CASES.STAGE_EN_GESTION'),
  },
]);

// N4 (revision de Jhan, PR #113): Karen espera nombres de mes, no 1-12.
const mesOptions = computed(() => [
  todos(),
  ...MESES.map(mes => ({ value: mes, label: nombreMes(mes, locale.value) })),
]);

// IND-21: meses por nombre y trimestres "T1 (Ene–Mar)". IND-22: un solo
// año a la vez, así que la etiqueta ya no lleva el año.
const etiquetaDeMes = periodo => etiquetaMes(periodo, locale.value);
const etiquetaDeTrimestre = periodo => etiquetaTrimestre(periodo, locale.value);
const formato = (valor, tipo) => formatearValor(valor, tipo, locale.value);

const opcionesDe = tipo =>
  computed(() => [
    todos(),
    ...(catalogos.value[tipo] || []).map(fila => ({
      value: fila.id,
      label: fila.nombre,
    })),
  ]);
// IND-23: las tiendas con datos en el año (las trae el servidor); el valor
// es el nombre normalizado con que el servidor cruza garantías y facturas.
const centroOptions = computed(() => [
  todos(),
  ...(datos.value?.centros_disponibles || []).map(centro => ({
    value: centro.valor,
    label: centro.etiqueta,
  })),
]);
// IND-24: "Producto" es un selector con búsqueda con los productos del año.
const productoOptions = computed(() => [
  todos(),
  ...(datos.value?.productos_disponibles || []).map(nombre => ({
    value: nombre,
    label: nombre,
  })),
]);
const motivoOptions = opcionesDe('motivos_garantia');
const detalleOptions = opcionesDe('detalles_tipificados');
const procesoOptions = opcionesDe('procesos_garantia');

// Panel de filtros (ajuste visual pedido sobre el mockup v12): una etiqueta
// fija por campo en vez de que el select muestre su nombre solo cuando esta
// vacio. Un solo array en vez de seis bloques <Select> casi identicos en el
// template. IND-22: orden del Dash CX (año/mes/centro/motivo/etapa); producto,
// proceso y detalle en la segunda fila.
const selectFiltrosPrincipales = computed(() => [
  {
    clave: 'anio',
    label: t('HELIC3_INDICADORES.FILTERS.YEAR'),
    opciones: anioOptions.value,
  },
  {
    clave: 'mes',
    label: t('HELIC3_INDICADORES.FILTERS.MONTH'),
    opciones: mesOptions.value,
  },
  {
    clave: 'centro_operacion',
    label: t('HELIC3_INDICADORES.FILTERS.OPERATION_CENTER'),
    opciones: centroOptions.value,
  },
  {
    clave: 'motivo_garantia_id',
    label: t('HELIC3_INDICADORES.FILTERS.MOTIVE'),
    opciones: motivoOptions.value,
  },
  {
    clave: 'estado',
    label: t('HELIC3_INDICADORES.FILTERS.ESTADO'),
    opciones: estadoOptions.value,
  },
]);

const selectFiltrosSecundarios = computed(() => [
  {
    clave: 'proceso_id',
    label: t('HELIC3_INDICADORES.FILTERS.PROCESS'),
    opciones: procesoOptions.value,
  },
  {
    clave: 'detalle_tipificado_id',
    label: t('HELIC3_INDICADORES.FILTERS.DETAIL'),
    opciones: detalleOptions.value,
  },
]);

const huboError = ref(false);
// IND-21: "Última actualización" del encabezado = hora de la última
// respuesta buena del servidor.
const ultimaActualizacion = ref(null);

// mismos filtros para cargar la tabla en pantalla y para descargarla en CSV
// (IND-05): el Excel siempre tiene que coincidir con lo que Karen esta viendo.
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
    await indicadoresStore.fetchGarantias(parametrosActuales());
    ultimaActualizacion.value = new Date();
  } catch (error) {
    huboError.value = true;
    useAlert(t('HELIC3_INDICADORES.ERROR'));
  }
};

// Detalle de clientes y casos (mockup v12): paginado aparte de los agregados
// de arriba, con los mismos filtros. Un cambio de filtro vuelve a la pagina 1
// (la pagina 7 de un filtro anterior no tiene por que existir en el nuevo).
const casos = computed(() => indicadoresStore.getGarantiasCasos);
const cargandoCasos = computed(
  () => indicadoresStore.getUIFlags.isFetchingGarantiasCasos
);
const casosPagina = ref(1);
const cargarCasos = async () => {
  try {
    await indicadoresStore.fetchGarantiasCasos(
      parametrosActuales(),
      casosPagina.value
    );
  } catch (error) {
    useAlert(t('HELIC3_INDICADORES.ERROR'));
  }
};
const irAPagina = pagina => {
  casosPagina.value = pagina;
  cargarCasos();
};
const cargarTodo = () => {
  cargar();
  casosPagina.value = 1;
  cargarCasos();
};

const descargando = reactive({});
const descargarCsv = async seccion => {
  descargando[seccion] = true;
  try {
    const response = await IndicadoresAPI.garantiasCsv(
      seccion,
      parametrosActuales()
    );
    downloadBlobResponse(response, `indicadores-garantias-${seccion}.csv`);
  } catch (error) {
    useAlert(t('HELIC3_INDICADORES.DOWNLOAD_ERROR'));
  } finally {
    descargando[seccion] = false;
  }
};

// Mismo criterio del mockup (data-action="stats-reset"): un solo click
// vuelve todo a su estado inicial -- filtros y los trimestres desplegados, no
// solo los selectores. El recargo de garantias/casos lo dispara el watch de
// abajo en cuanto cambia algun filtro; si ya estaban todos vacios, no hay
// nada que recargar, pero los despliegues igual se cierran.
const trimestreSeleccionado = ref(null);
const trimestreMotivoSeleccionado = ref(null);
const trimestreDetalleSeleccionado = ref(null);
// IND-23: despliegue tienda -> trimestre -> mes de "Centro de operación".
const tiendaAbierta = ref(null);
const trimestreTienda = ref(null);
const volverATiendas = () => {
  tiendaAbierta.value = null;
  trimestreTienda.value = null;
};

const limpiarFiltros = () => {
  Object.assign(filtros, FILTROS_INICIALES);
  volverATiendas();
  trimestreSeleccionado.value = null;
  trimestreMotivoSeleccionado.value = null;
  trimestreDetalleSeleccionado.value = null;
  casosPagina.value = 1;
};

// Ajuste de interactividad (mockup v12): click en un mes de "Detalle mensual"
// (o en su barra de "Recuento por mes"), en una tienda o en un producto filtra
// el resto del tablero. IND-21: como en el Dash CX, un clic sobre el valor ya
// filtrado quita ese filtro.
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

const seleccionarCentro = centro => {
  if (!centro || centro === SIN_TIENDA) return;
  filtros.centro_operacion = filtros.centro_operacion === centro ? '' : centro;
};

// Paridad con el Dash CX: clic en una barra de "Recuento por producto" filtra
// todo el tablero por ese producto (mismo filtro que el selector de arriba).
const seleccionarProducto = nombre => {
  if (!nombre) return;
  filtros.producto = filtros.producto === nombre ? '' : nombre;
};

// Quitar un filtro individual sin tocar los demás (la "x" de cada tabla, igual
// que la de las matrices por trimestre). IND-22: el año siempre queda puesto.
const limpiarPeriodo = () => {
  filtros.mes = '';
};

const cargarCatalogos = async () => {
  try {
    await store.dispatch('tickets/getCatalogos');
  } catch (error) {
    // los selectores quedan vacios; cargar() sigue sin depender de esto.
  }
};

onMounted(() => {
  cargarCatalogos();
  cargarTodo();
});

// los selectores aplican de inmediato: los indicadores son pocas filas
// (GROUP BY), no vale la pena filtrar en cliente ni paginar.
watch(
  () => [
    filtros.anio,
    filtros.mes,
    filtros.centro_operacion,
    filtros.motivo_garantia_id,
    filtros.estado,
    filtros.detalle_tipificado_id,
    filtros.proceso_id,
    filtros.producto,
  ],
  cargarTodo
);

// Otro año u otra tienda cambian las filas del despliegue: vuelve a tiendas.
watch(() => [filtros.anio, filtros.centro_operacion], volverATiendas);

// IND-22: un año (o mes) con facturas y sin garantías sí tiene datos: se ve
// con 0 garantías y ratio 0%.
const sinDatos = computed(
  () =>
    !!datos.value &&
    datos.value.kpis.garantias === 0 &&
    !datos.value.kpis.facturas
);

// IND-21/22: las cinco tarjetas del Dash CX con borde de color (azul, verde,
// ámbar, cian, azul). "Productos" pasa al encabezado del bloque Productos.
const kpiCards = computed(() => {
  const kpis = datos.value?.kpis;
  return [
    {
      label: t('HELIC3_INDICADORES.GARANTIAS.KPI_TOTAL'),
      valor: kpis && formato(kpis.garantias),
      descripcion: t('HELIC3_INDICADORES.GARANTIAS.KPI_TOTAL_DESC'),
      color: 'blue',
    },
    {
      label: t('HELIC3_INDICADORES.GARANTIAS.KPI_SOLVED'),
      valor: kpis && formato(kpis.solucionadas),
      descripcion: t('HELIC3_INDICADORES.GARANTIAS.KPI_SOLVED_DESC'),
      color: 'teal',
    },
    {
      label: t('HELIC3_INDICADORES.GARANTIAS.KPI_IN_PROGRESS'),
      valor: kpis && formato(kpis.en_proceso),
      descripcion: t('HELIC3_INDICADORES.GARANTIAS.KPI_IN_PROGRESS_DESC'),
      color: 'amber',
    },
    {
      label: t('HELIC3_INDICADORES.GARANTIAS.KPI_INVOICES'),
      valor: kpis && formato(kpis.facturas),
      descripcion: t('HELIC3_INDICADORES.GARANTIAS.KPI_INVOICES_DESC'),
      color: 'iris',
    },
    {
      label: t('HELIC3_INDICADORES.GARANTIAS.KPI_RATIO'),
      valor: kpis && formato(kpis.ratio, 'porcentaje'),
      descripcion: t('HELIC3_INDICADORES.GARANTIAS.KPI_RATIO_DESC'),
      color: 'blue',
    },
  ];
});

// IND-21: fila Total de cada tabla, sumada sobre las filas que se ven.
const sumar = (filas, campo) =>
  filas.reduce((suma, fila) => suma + (fila[campo] || 0), 0);
const filaTotal = (filas, campos, columnaEtiqueta) => ({
  [columnaEtiqueta]: t('HELIC3_INDICADORES.GARANTIAS.TOTAL_COLUMN'),
  ...Object.fromEntries(campos.map(campo => [campo, sumar(filas, campo)])),
});
const trimestreDeMes = periodo =>
  Math.floor((Number(periodo.split('-')[1]) - 1) / 3) + 1;

// mismo redondeo que Helic3::Indicadores::Garantias#ratio_de
const ratioDe = (garantias, facturas) =>
  facturas ? Math.round((garantias / facturas) * 10000) / 100 : 0;

// IND-22: detalle mensual y trimestral con las columnas del Dash CX. El
// Total suma las filas y recalcula el ratio del conjunto, así coincide con
// las tarjetas.
const CAMPOS_PERIODO = [
  'cantidad',
  'facturas',
  'solucionadas',
  'en_proceso',
  'subtotal',
];
const columnasPeriodo = primera => [
  { clave: 'periodo', etiqueta: primera },
  {
    clave: 'cantidad',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.COUNT'),
    numerica: true,
    formato: 'numero',
    clase: 'font-medium text-n-slate-12',
  },
  {
    clave: 'facturas',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.KPI_INVOICES'),
    numerica: true,
    formato: 'numero',
  },
  {
    clave: 'ratio',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.RATIO'),
    numerica: true,
    formato: 'porcentaje',
    clase: 'font-medium text-n-slate-12',
  },
  {
    clave: 'solucionadas',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.KPI_SOLVED'),
    numerica: true,
    formato: 'numero',
    clase: 'text-n-teal-11',
  },
  {
    clave: 'en_proceso',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.IN_MANAGEMENT'),
    numerica: true,
    formato: 'numero',
    clase: 'text-n-amber-11',
  },
  {
    clave: 'subtotal',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.SUBTOTAL'),
    numerica: true,
    formato: 'moneda',
  },
];
const columnasMensual = computed(() =>
  columnasPeriodo(t('HELIC3_INDICADORES.FILTERS.MONTH'))
);
const columnasTrimestral = computed(() =>
  columnasPeriodo(t('HELIC3_INDICADORES.GARANTIAS.QUARTER_COLUMN'))
);
const totalPeriodo = filas => {
  const total = filaTotal(filas, CAMPOS_PERIODO, 'periodo');
  return { ...total, ratio: ratioDe(total.cantidad, total.facturas) };
};
const totalMensual = computed(() => totalPeriodo(datos.value?.mensual || []));
const totalTrimestral = computed(() =>
  totalPeriodo(datos.value?.trimestral || [])
);

// "Recuento vs ratio" del Dash CX: barras de garantías (eje "Cant.") y línea
// del ratio garantías ÷ facturas (eje derecho).
const graficaDe = filas => ({
  categories: filas.map(fila => fila.periodo),
  categoryLabels: filas.map(fila => etiquetaDeMes(fila.periodo)),
  barData: filas.map(fila => fila.cantidad),
  lineData: filas.map(fila => fila.ratio),
});
const graficaMensual = computed(() => graficaDe(datos.value?.mensual || []));

// Detalle trimestral: click en un trimestre despliega sus meses (mockup v12:
// "al hacer click en la fecha debe dar un diagrama e info sobre esos meses").
// Sin pedir nada al backend: el detalle mensual ya esta completo en memoria,
// solo se filtra por el rango de meses del trimestre elegido.
const seleccionarTrimestre = periodo => {
  trimestreSeleccionado.value =
    trimestreSeleccionado.value === periodo ? null : periodo;
};
const mesesDelTrimestre = periodo => {
  const [anioTexto, trimestreTexto] = periodo.split('-T');
  const trimestre = Number(trimestreTexto);
  const primerMes = (trimestre - 1) * 3 + 1;
  const ultimoMes = trimestre * 3;
  return (datos.value?.mensual || []).filter(fila => {
    const [anioFila, mesFila] = fila.periodo.split('-').map(Number);
    return (
      String(anioFila) === anioTexto &&
      mesFila >= primerMes &&
      mesFila <= ultimoMes
    );
  });
};
const filaTrimestreSeleccionada = computed(() =>
  (datos.value?.trimestral || []).find(
    fila => fila.periodo === trimestreSeleccionado.value
  )
);
const graficaTrimestre = computed(() =>
  graficaDe(
    trimestreSeleccionado.value
      ? mesesDelTrimestre(trimestreSeleccionado.value)
      : []
  )
);
const tituloTrimestreSeleccionado = computed(() =>
  trimestreSeleccionado.value
    ? t('HELIC3_INDICADORES.GARANTIAS.QUARTER_DETAIL_TITLE', {
        trimestre: etiquetaDeTrimestre(trimestreSeleccionado.value),
      })
    : ''
);

// N3 (revision de Jhan, PR #113): el backend ya no quema "Sin ciudad"/"Sin
// motivo"/etc en español -- devuelve etiqueta: null para que el frontend
// traduzca. por_producto no entra aqui: Jhan solo senalo ciudad/motivo/
// detalle/proceso.
const ETIQUETA_SIN_DATO = {
  BY_CENTER: 'NO_STORE',
  BY_MOTIVE: 'NO_MOTIVE',
  BY_DETAIL: 'NO_DETAIL',
  BY_STAGE: 'NO_STAGE',
};
const etiquetaDe = (seccionTitulo, etiqueta) => {
  if (etiqueta !== null && etiqueta !== undefined) return etiqueta;
  const clave = ETIQUETA_SIN_DATO[seccionTitulo];
  return clave ? t(`HELIC3_INDICADORES.GARANTIAS.${clave}`) : etiqueta;
};

// IND-23: "Centro de operación" y "Ratio por tienda" del Dash CX, por TIENDA,
// en tres niveles: tiendas -> trimestres de una tienda -> meses de un
// trimestre. Los niveles 2 y 3 salen de centro_por_mes, sin otra consulta.
// Cada nivel tiene su fila Total con el ratio del conjunto.
const filaDeRatio = (clave, etiqueta, filas) => {
  const cantidad = sumar(filas, 'cantidad');
  const facturas = sumar(filas, 'facturas');
  return {
    clave,
    etiqueta,
    cantidad,
    facturas,
    ratio: ratioDe(cantidad, facturas),
  };
};
const trimestreDePeriodo = periodo =>
  `${periodo.split('-')[0]}-T${trimestreDeMes(periodo)}`;
const mesesDeTienda = computed(() => {
  if (!tiendaAbierta.value) return [];
  const centro =
    tiendaAbierta.value.clave === SIN_TIENDA ? null : tiendaAbierta.value.clave;
  return (datos.value?.centro_por_mes || []).filter(
    fila => fila.centro === centro
  );
});
const agruparPor = (filas, claveDe, etiquetar) => {
  const claves = [...new Set(filas.map(claveDe))].sort();
  return claves.map(clave =>
    filaDeRatio(
      clave,
      etiquetar(clave),
      filas.filter(fila => claveDe(fila) === clave)
    )
  );
};
const nivelCentro = computed(() => {
  if (trimestreTienda.value) return 'mes';
  return tiendaAbierta.value ? 'trimestre' : 'tienda';
});
const filasCentro = computed(() => {
  if (nivelCentro.value === 'tienda') {
    return (datos.value?.por_centro || []).map(fila => ({
      ...fila,
      clave: fila.valor ?? SIN_TIENDA,
      etiqueta: etiquetaDe('BY_CENTER', fila.etiqueta),
    }));
  }
  if (nivelCentro.value === 'trimestre') {
    return agruparPor(
      mesesDeTienda.value,
      fila => trimestreDePeriodo(fila.periodo),
      etiquetaDeTrimestre
    );
  }
  return agruparPor(
    mesesDeTienda.value.filter(
      fila => trimestreDePeriodo(fila.periodo) === trimestreTienda.value
    ),
    fila => fila.periodo,
    etiquetaDeMes
  );
});
const columnasCentro = computed(() => [
  {
    clave: 'etiqueta',
    etiqueta: {
      tienda: t('HELIC3_INDICADORES.GARANTIAS.STORE_COLUMN'),
      trimestre: t('HELIC3_INDICADORES.GARANTIAS.QUARTER_COLUMN'),
      mes: t('HELIC3_INDICADORES.FILTERS.MONTH'),
    }[nivelCentro.value],
  },
  {
    clave: 'cantidad',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.KPI_TOTAL'),
    numerica: true,
    formato: 'numero',
  },
  {
    clave: 'facturas',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.KPI_INVOICES'),
    numerica: true,
    formato: 'numero',
  },
  {
    clave: 'ratio',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.KPI_RATIO'),
    numerica: true,
    formato: 'porcentaje',
    clase: 'font-medium text-n-slate-12',
  },
]);
const totalCentro = computed(() => ({
  ...filaDeRatio(null, null, filasCentro.value),
  etiqueta: t('HELIC3_INDICADORES.GARANTIAS.TOTAL_COLUMN'),
}));
const tituloCentro = computed(() =>
  [
    t('HELIC3_INDICADORES.GARANTIAS.BY_CENTER'),
    tiendaAbierta.value?.etiqueta,
    trimestreTienda.value && etiquetaDeTrimestre(trimestreTienda.value),
  ]
    .filter(Boolean)
    .join(' · ')
);
const abrirFilaCentro = fila => {
  if (nivelCentro.value === 'tienda') {
    tiendaAbierta.value = { clave: fila.clave, etiqueta: fila.etiqueta };
  } else if (nivelCentro.value === 'trimestre') {
    trimestreTienda.value = fila.clave;
  }
};
const barrasRatioCentro = computed(() =>
  filasCentro.value.map(fila => ({
    clave: fila.clave,
    etiqueta: fila.etiqueta,
    valor: fila.ratio,
  }))
);
// En el nivel de tiendas, clic en una barra filtra toda la pestaña.
const seleccionarBarraCentro = clave => {
  if (nivelCentro.value === 'tienda') seleccionarCentro(clave);
};

// "Por producto" (top 20) + "Recuento por producto" (paridad con Devoluciones
// y el Dash CX).
const columnasProducto = computed(() => [
  { clave: 'etiqueta', etiqueta: t('HELIC3_INDICADORES.FILTERS.PRODUCT') },
  {
    clave: 'cantidad',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.COUNT'),
    numerica: true,
    clase: 'font-medium text-n-slate-12',
  },
]);
const totalProducto = computed(() =>
  filaTotal(datos.value?.por_producto || [], ['cantidad'], 'etiqueta')
);
// IND-24: clic en una fila de "Por producto" abre "Detalle: {producto}" con
// sus garantías una por una, con los filtros de la pestaña.
const detalleProductoRef = ref(null);
const filtrosSinProducto = computed(() => {
  const { producto, ...resto } = parametrosActuales();
  return resto;
});
const abrirDetalleProducto = nombre => detalleProductoRef.value.abrir(nombre);

const barrasProducto = computed(() =>
  (datos.value?.por_producto || []).map(fila => ({
    etiqueta: fila.etiqueta,
    valor: fila.cantidad,
  }))
);

// Paridad con el Dash CX ("Garantías por motivo"/"Detalle tipificado"): matriz
// motivo/detalle x trimestre con gráfico de colores; click en un trimestre lo
// despliega por mes. Misma mecánica que DevolucionesTab.vue (la fuente es
// motivo_por_mes/detalle_por_mes, el trimestre viene agregado del backend).
const TRIMESTRES_NUMERO = { T1: 1, T2: 2, T3: 3, T4: 4 };

const alternarTrimestre = (seleccionadoRef, trimestre) => {
  seleccionadoRef.value =
    seleccionadoRef.value === trimestre ? null : trimestre;
};

// Pivotea {motivo/detalle, periodo, cantidad} (lo que trae *_por_mes) a series
// por nombre, recortadas al trimestre clickeado -- el periodo trae el año, así
// que con el filtro de Año en "Todos" cada año del trimestre es su columna.
const pivotPorMes = (filas, campo, trimestre, etiquetaSinDato) => {
  const delTrimestre = filas.filter(
    fila => TRIMESTRES_NUMERO[trimestre] === trimestreDeMes(fila.periodo)
  );
  const categorias = [
    ...new Set(delTrimestre.map(fila => fila.periodo)),
  ].sort();
  const nombres = [
    ...new Set(delTrimestre.map(fila => fila[campo] ?? etiquetaSinDato)),
  ];
  const series = nombres.map(nombre => ({
    nombre,
    valores: categorias.map(
      periodo =>
        delTrimestre.find(
          fila =>
            (fila[campo] ?? etiquetaSinDato) === nombre &&
            fila.periodo === periodo
        )?.cantidad || 0
    ),
  }));
  return { categorias, series };
};

// IND-25: el id del catálogo de un motivo/detalle a partir de su nombre (el
// que traen las matrices), para filtrar desde la gráfica con el mismo filtro
// de arriba. "Sin motivo"/"Sin detalle" no tienen id y no filtran.
const idDeCatalogo = (tipo, nombre) =>
  (catalogos.value[tipo] || []).find(fila => fila.nombre === nombre)?.id ??
  null;

// IND-21: la matriz (por trimestre o desplegada por mes) sale como columnas +
// filas + Total para TablaIndicador, y como categorías + series para la
// gráfica; las dos vistas comparten los mismos números. IND-25: como el Dash
// CX, solo los trimestres con datos, celdas en 0 vacías y orden por total.
const armarMatriz = ({
  columna,
  filasTrimestre,
  filasMes,
  campo,
  catalogo,
  seleccionado,
  etiquetaSinDato,
}) => {
  const series = seleccionado
    ? pivotPorMes(filasMes, campo, seleccionado, etiquetaSinDato).series
    : filasTrimestre.map(fila => ({
        nombre: fila[campo] ?? etiquetaSinDato,
        valores: [fila.t1, fila.t2, fila.t3, fila.t4],
      }));
  const categorias = seleccionado
    ? pivotPorMes(filasMes, campo, seleccionado, etiquetaSinDato).categorias
    : TRIMESTRES.filter((_, indice) =>
        series.some(serie => serie.valores[indice] > 0)
      );
  const valoresDe = serie =>
    seleccionado
      ? serie.valores
      : categorias.map(
          categoria => serie.valores[TRIMESTRES_NUMERO[categoria] - 1]
        );
  const seriesVisibles = series.map(serie => ({
    nombre: serie.nombre,
    valores: valoresDe(serie),
  }));
  const etiquetasCategoria = categorias.map(categoria =>
    seleccionado ? etiquetaDeMes(categoria) : etiquetaDeTrimestre(categoria)
  );
  const columnas = [
    { clave: 'nombre', etiqueta: t(`HELIC3_INDICADORES.GARANTIAS.${columna}`) },
    ...categorias.map((categoria, indice) => ({
      clave: categoria,
      etiqueta: etiquetasCategoria[indice],
      numerica: true,
      vacioSiCero: true,
    })),
    {
      clave: 'total',
      etiqueta: t('HELIC3_INDICADORES.GARANTIAS.TOTAL_COLUMN'),
      numerica: true,
      clase: 'font-medium text-n-slate-12',
    },
  ];
  const filas = seriesVisibles
    .map(serie => ({
      nombre: serie.nombre,
      valor:
        serie.nombre === etiquetaSinDato
          ? null
          : idDeCatalogo(catalogo, serie.nombre),
      ...Object.fromEntries(
        categorias.map((categoria, indice) => [
          categoria,
          serie.valores[indice],
        ])
      ),
      total: serie.valores.reduce((suma, valor) => suma + (valor || 0), 0),
    }))
    .sort((a, b) => b.total - a.total);
  return {
    columnas,
    filas,
    total: filaTotal(filas, [...categorias, 'total'], 'nombre'),
    categorias,
    etiquetasCategoria,
    series: filas.map(fila => ({
      nombre: fila.nombre,
      valores: categorias.map(categoria => fila[categoria]),
    })),
  };
};

// IND-25: clic sobre un motivo/detalle ya filtrado quita el filtro.
const alternarFiltro = (clave, id) => {
  if (id === null) return;
  filtros[clave] = String(filtros[clave]) === String(id) ? '' : id;
};

const bloquesMatriz = computed(() => [
  {
    clave: 'motivo_por_trimestre',
    tipo: 'motivo',
    filtro: 'motivo_garantia_id',
    tituloTexto: t('HELIC3_INDICADORES.GARANTIAS.MOTIVE_QUARTER'),
    subtituloTexto: t('HELIC3_INDICADORES.GARANTIAS.MOTIVE_QUARTER_SUBTITLE'),
    seleccionado: trimestreMotivoSeleccionado.value,
    seleccionar: trimestre =>
      alternarTrimestre(trimestreMotivoSeleccionado, trimestre),
    ...armarMatriz({
      columna: 'MOTIVE_COLUMN',
      filasTrimestre: datos.value?.motivo_por_trimestre || [],
      filasMes: datos.value?.motivo_por_mes || [],
      campo: 'motivo',
      catalogo: 'motivos_garantia',
      seleccionado: trimestreMotivoSeleccionado.value,
      etiquetaSinDato: t('HELIC3_INDICADORES.GARANTIAS.NO_MOTIVE'),
    }),
  },
  {
    clave: 'detalle_por_trimestre',
    tipo: 'detalle',
    filtro: 'detalle_tipificado_id',
    tituloTexto: t('HELIC3_INDICADORES.GARANTIAS.DETAIL_QUARTER'),
    subtituloTexto: t('HELIC3_INDICADORES.GARANTIAS.DETAIL_QUARTER_SUBTITLE'),
    seleccionado: trimestreDetalleSeleccionado.value,
    seleccionar: trimestre =>
      alternarTrimestre(trimestreDetalleSeleccionado, trimestre),
    ...armarMatriz({
      columna: 'DETAIL_COLUMN',
      filasTrimestre: datos.value?.detalle_por_trimestre || [],
      filasMes: datos.value?.detalle_por_mes || [],
      campo: 'detalle',
      catalogo: 'detalles_tipificados',
      seleccionado: trimestreDetalleSeleccionado.value,
      etiquetaSinDato: t('HELIC3_INDICADORES.GARANTIAS.NO_DETAIL'),
    }),
  },
]);

// "Garantías por motivo": sin trimestre abierto, clic en una barra abre ese
// trimestre; con el trimestre abierto, clic en una barra filtra ese motivo.
const SIN_DATO = 'sin-dato';
const clicGraficaMotivo = (bloque, categoria, serie) => {
  if (!bloque.seleccionado) {
    bloque.seleccionar(categoria);
    return;
  }
  const fila = bloque.filas.find(item => item.nombre === serie);
  if (fila) alternarFiltro(bloque.filtro, fila.valor);
};
// "Detalle tipificado": barras horizontales con el total por detalle; clic
// filtra ese detalle.
const barrasDe = bloque =>
  bloque.filas.map(fila => ({
    clave: fila.valor ?? SIN_DATO,
    etiqueta: fila.nombre,
    valor: fila.total,
  }));
const clicBarraDetalle = (bloque, clave) => {
  if (clave !== SIN_DATO) alternarFiltro(bloque.filtro, clave);
};

// "Detalle de clientes y casos" (mockup v12, data-stats-record/data-month):
// el semaforo ya viene calculado del backend (PLZ-01); aqui solo se traduce
// a color + texto, igual que el resto de etiquetas de esta pantalla.
const COLOR_VENCIMIENTO = {
  rojo: 'text-n-ruby-11',
  amarillo: 'text-n-amber-11',
  verde: 'text-n-slate-11',
  solucionada: 'text-n-teal-11',
};
const colorVencimiento = estado =>
  COLOR_VENCIMIENTO[estado] || 'text-n-slate-11';
const textoVencimiento = fila => {
  if (fila.vencimiento.estado === 'solucionada') {
    return t('HELIC3_INDICADORES.GARANTIAS.CASES.DUE_DONE');
  }
  const dias = fila.vencimiento.saldo_dias_habiles;
  return dias < 0
    ? t('HELIC3_INDICADORES.GARANTIAS.CASES.DUE_OVERDUE', {
        dias: Math.abs(dias),
      })
    : t('HELIC3_INDICADORES.GARANTIAS.CASES.DUE_REMAINING', { dias });
};

// Mismo patron de PqrDetailPage.vue (conversacionUrl): se navega por
// display_id (el id de conversacion que expone Chatwoot), nunca por el id de
// base de datos -- "Ver caso" abre la conversacion real, no un modal.
const conversacionUrlDe = fila =>
  fila.conversation_display_id
    ? {
        name: 'inbox_conversation',
        params: {
          accountId: route.params.accountId,
          conversation_id: fila.conversation_display_id,
        },
      }
    : null;
</script>

<template>
  <div class="flex flex-col gap-6">
    <EstadoSincronizacion
      :cargando="cargando"
      :error="huboError"
      :actualizado="ultimaActualizacion"
    />

    <!-- Filtros (mismo agrupamiento del mockup v12) -->
    <div class="p-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1">
      <div class="grid grid-cols-2 gap-3 md:grid-cols-3 lg:grid-cols-5">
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
            {{ t('HELIC3_INDICADORES.FILTERS.PRODUCT') }}
          </label>
          <ComboBox
            v-model="filtros.producto"
            :options="productoOptions"
            :search-placeholder="
              t('HELIC3_INDICADORES.GARANTIAS.PRODUCT_SEARCH')
            "
          />
        </div>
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

    <!-- CA: un fallo del servidor no debe dejar el panel en blanco sin
    explicacion -- queda el aviso (ya avisado tambien por toast) y un boton
    para reintentar sin tener que tocar un filtro. -->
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
        <!-- Tarjetas KPI con borde de color, como el Dash CX -->
        <div class="grid grid-cols-2 gap-3 md:grid-cols-3 xl:grid-cols-5">
          <KpiCard
            v-for="tarjeta in kpiCards"
            :key="tarjeta.label"
            v-bind="tarjeta"
          />
        </div>

        <!-- Detalle mensual: tabla + gráfica (mockup v12, "Detalle mensual" / "Recuento vs. ratio") -->
        <div class="grid grid-cols-1 gap-3 xl:grid-cols-[1.7fr_1fr]">
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.GARANTIAS.MONTHLY')"
            :subtitulo="t('HELIC3_INDICADORES.GARANTIAS.MONTHLY_SUBTITLE')"
          >
            <template #acciones>
              <Button
                v-if="filtros.mes"
                icon="i-lucide-arrow-left"
                :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="limpiarPeriodo"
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
            :titulo="t('HELIC3_INDICADORES.GARANTIAS.MONTHLY_CHART')"
            :subtitulo="t('HELIC3_INDICADORES.GARANTIAS.MONTHLY_SUBTITLE')"
          >
            <ComboBarLineChart
              v-if="datos.mensual.length"
              v-bind="graficaMensual"
              :bar-label="t('HELIC3_INDICADORES.GARANTIAS.COUNT')"
              :bar-axis-title="t('HELIC3_INDICADORES.GARANTIAS.AXIS_COUNT')"
              :line-label="t('HELIC3_INDICADORES.GARANTIAS.RATIO')"
              :line-axis-title="t('HELIC3_INDICADORES.GARANTIAS.AXIS_RATIO')"
              :selected-category="periodoFiltrado"
              :height="ALTURA_GRAFICA"
              :aria-label="t('HELIC3_INDICADORES.GARANTIAS.MONTHLY_CHART')"
              @select-category="seleccionarPeriodo"
            />
          </BloqueIndicador>
        </div>

        <!-- Detalle trimestral: tabla a todo el ancho (mockup v12) -->
        <BloqueIndicador
          :titulo="t('HELIC3_INDICADORES.GARANTIAS.QUARTERLY')"
          :subtitulo="t('HELIC3_INDICADORES.GARANTIAS.QUARTERLY_SUBTITLE')"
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
                  trimestreSeleccionado === fila.periodo
                    ? 'text-n-brand font-medium'
                    : 'text-n-slate-11'
                "
                @click="seleccionarTrimestre(fila.periodo)"
              >
                {{ etiquetaDeTrimestre(fila.periodo) }}
              </button>
            </template>
          </TablaIndicador>

          <!-- Detalle del trimestre elegido: info + grafica de sus meses
          (mockup v12). Se calcula en el cliente, sin pedir nada nuevo al
          backend -- el detalle mensual ya esta completo en memoria. -->
          <div
            v-if="trimestreSeleccionado && filaTrimestreSeleccionada"
            class="p-4 mt-4 rounded-xl bg-n-solid-2"
          >
            <div class="flex items-start justify-between gap-3">
              <p class="text-sm font-medium text-n-slate-12">
                {{ tituloTrimestreSeleccionado }}
              </p>
              <Button
                icon="i-lucide-x"
                variant="ghost"
                color="slate"
                size="xs"
                @click="trimestreSeleccionado = null"
              />
            </div>
            <div class="flex flex-wrap gap-6 mt-2 text-xs text-n-slate-11">
              <span>
                {{ t('HELIC3_INDICADORES.GARANTIAS.COUNT') }}:
                <strong class="text-n-slate-12">{{
                  filaTrimestreSeleccionada.cantidad
                }}</strong>
              </span>
              <span>
                {{ t('HELIC3_INDICADORES.GARANTIAS.KPI_SOLVED') }}:
                <strong class="text-n-teal-11">{{
                  filaTrimestreSeleccionada.solucionadas
                }}</strong>
              </span>
              <span>
                {{ t('HELIC3_INDICADORES.GARANTIAS.KPI_IN_PROGRESS') }}:
                <strong class="text-n-amber-11">{{
                  filaTrimestreSeleccionada.en_proceso
                }}</strong>
              </span>
            </div>
            <ComboBarLineChart
              v-if="graficaTrimestre.categories.length"
              class="mt-4"
              v-bind="graficaTrimestre"
              :bar-label="t('HELIC3_INDICADORES.GARANTIAS.COUNT')"
              :bar-axis-title="t('HELIC3_INDICADORES.GARANTIAS.AXIS_COUNT')"
              :line-label="t('HELIC3_INDICADORES.GARANTIAS.RATIO')"
              :line-axis-title="t('HELIC3_INDICADORES.GARANTIAS.AXIS_RATIO')"
              :selected-category="periodoFiltrado"
              :height="180"
              :aria-label="tituloTrimestreSeleccionado"
              @select-category="seleccionarPeriodo"
            />
          </div>
        </BloqueIndicador>

        <!-- IND-23: "Centro de operación" por tienda, desplegable tienda ->
        trimestre -> mes, + "Ratio por tienda" con las filas del nivel actual -->
        <div class="grid grid-cols-1 gap-3 lg:grid-cols-[1.4fr_1fr]">
          <BloqueIndicador
            :titulo="tituloCentro"
            :subtitulo="t('HELIC3_INDICADORES.GARANTIAS.CENTER_SUBTITLE')"
          >
            <template #acciones>
              <Button
                v-if="nivelCentro !== 'tienda'"
                icon="i-lucide-arrow-left"
                :label="t('HELIC3_INDICADORES.GARANTIAS.BACK_TO_STORES')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="volverATiendas"
              />
              <Button
                v-if="nivelCentro === 'mes'"
                icon="i-lucide-arrow-left"
                :label="tiendaAbierta.etiqueta"
                variant="ghost"
                color="slate"
                size="xs"
                @click="trimestreTienda = null"
              />
              <Button
                v-if="filtros.centro_operacion"
                icon="i-lucide-x"
                :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="filtros.centro_operacion = ''"
              />
              <Button
                icon="i-lucide-download"
                variant="ghost"
                color="slate"
                size="xs"
                :is-loading="descargando.por_centro"
                :title="t('HELIC3_INDICADORES.DOWNLOAD')"
                @click="descargarCsv('por_centro')"
              />
            </template>
            <TablaIndicador
              :columnas="columnasCentro"
              :filas="filasCentro"
              :total="totalCentro"
              clave-fila="clave"
            >
              <template #celda-etiqueta="{ fila }">
                <span v-if="nivelCentro === 'mes'" class="text-n-slate-11">
                  {{ fila.etiqueta }}
                </span>
                <button
                  v-else
                  type="button"
                  class="text-start hover:text-n-brand"
                  :class="
                    filtros.centro_operacion === fila.clave
                      ? 'text-n-brand font-medium'
                      : 'text-n-slate-11'
                  "
                  @click="abrirFilaCentro(fila)"
                >
                  {{ fila.etiqueta }}
                </button>
              </template>
            </TablaIndicador>
          </BloqueIndicador>
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.GARANTIAS.RATIO_CHART')"
            :subtitulo="t('HELIC3_INDICADORES.GARANTIAS.RATIO_CHART_SUBTITLE')"
          >
            <HorizontalBarChart
              :items="barrasRatioCentro"
              format="porcentaje"
              :value-label="t('HELIC3_INDICADORES.GARANTIAS.KPI_RATIO')"
              :selected="filtros.centro_operacion || null"
              :aria-label="t('HELIC3_INDICADORES.GARANTIAS.RATIO_CHART')"
              @select="seleccionarBarraCentro"
            />
          </BloqueIndicador>
        </div>

        <!-- Motivo/Detalle por trimestre (paridad con el Dash CX): matriz
        T1-T4 + gráfico de colores por motivo/detalle; click en un trimestre
        lo despliega por mes, igual que "Detalle trimestral" y que Devoluciones. -->
        <BloqueIndicador
          v-for="bloque in bloquesMatriz"
          :key="bloque.clave"
          :titulo="bloque.tituloTexto"
          :subtitulo="bloque.subtituloTexto"
        >
          <template #acciones>
            <Button
              v-if="bloque.seleccionado"
              icon="i-lucide-arrow-left"
              :label="t('HELIC3_INDICADORES.GARANTIAS.BACK_TO_QUARTERS')"
              variant="ghost"
              color="slate"
              size="xs"
              @click="bloque.seleccionar(bloque.seleccionado)"
            />
            <Button
              v-if="filtros[bloque.filtro]"
              icon="i-lucide-x"
              :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
              variant="ghost"
              color="slate"
              size="xs"
              @click="filtros[bloque.filtro] = ''"
            />
            <Button
              icon="i-lucide-download"
              variant="ghost"
              color="slate"
              size="xs"
              :is-loading="descargando[bloque.clave]"
              :title="t('HELIC3_INDICADORES.DOWNLOAD')"
              @click="descargarCsv(bloque.clave)"
            />
          </template>
          <div class="grid grid-cols-1 gap-3 xl:grid-cols-[1.4fr_1fr]">
            <TablaIndicador
              :columnas="bloque.columnas"
              :filas="bloque.filas"
              :total="bloque.total"
              clave-fila="nombre"
            >
              <!-- IND-25: "T1 ↓" despliega los meses de ese trimestre -->
              <template
                v-for="categoria in bloque.seleccionado
                  ? []
                  : bloque.categorias"
                :key="categoria"
                #[`encabezado-${categoria}`]="{ columna }"
              >
                <button
                  type="button"
                  class="inline-flex items-center gap-1 hover:text-n-brand"
                  data-testid="abrir-trimestre"
                  @click="bloque.seleccionar(categoria)"
                >
                  {{ columna.etiqueta }}
                  <span class="i-lucide-chevron-down size-3" />
                </button>
              </template>
            </TablaIndicador>
            <div class="min-w-0">
              <MultiSeriesBarChart
                v-if="bloque.tipo === 'motivo'"
                :categories="bloque.categorias"
                :category-labels="bloque.etiquetasCategoria"
                :series="bloque.series"
                :selected-category="bloque.seleccionado"
                :aria-label="bloque.tituloTexto"
                @select-category="
                  (categoria, serie) =>
                    clicGraficaMotivo(bloque, categoria, serie)
                "
              />
              <HorizontalBarChart
                v-else
                :items="barrasDe(bloque)"
                :value-label="t('HELIC3_INDICADORES.GARANTIAS.COUNT_PRODUCTS')"
                :selected="filtros[bloque.filtro] || null"
                :aria-label="bloque.tituloTexto"
                @select="clave => clicBarraDetalle(bloque, clave)"
              />
            </div>
          </div>
        </BloqueIndicador>

        <!-- Por producto (top 20): tabla clickeable + "Recuento por producto",
        igual que Devoluciones y el Dash CX. Reemplaza las tablas planas de
        motivo/detalle/etapa: motivo y detalle ya salen (con su total) en las
        matrices por trimestre de arriba, y "por etapa" el Dash CX no la tiene. -->
        <div class="grid grid-cols-1 gap-3 xl:grid-cols-[1.4fr_1fr]">
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.GARANTIAS.BY_PRODUCT')"
          >
            <template #acciones>
              <span class="me-2 text-xs text-n-slate-11">
                {{ t('HELIC3_INDICADORES.GARANTIAS.KPI_PRODUCTS') }}:
                <strong class="tabular-nums text-n-slate-12">
                  {{ formato(datos.kpis.productos) }}
                </strong>
              </span>
              <Button
                v-if="filtros.producto"
                icon="i-lucide-arrow-left"
                :label="t('HELIC3_INDICADORES.FILTERS.REMOVE')"
                variant="ghost"
                color="slate"
                size="xs"
                @click="filtros.producto = ''"
              />
              <Button
                icon="i-lucide-download"
                variant="ghost"
                color="slate"
                size="xs"
                :is-loading="descargando.por_producto"
                :title="t('HELIC3_INDICADORES.DOWNLOAD')"
                @click="descargarCsv('por_producto')"
              />
            </template>
            <TablaIndicador
              :columnas="columnasProducto"
              :filas="datos.por_producto || []"
              :total="totalProducto"
              clave-fila="etiqueta"
            >
              <template #celda-etiqueta="{ fila }">
                <button
                  type="button"
                  class="text-start hover:text-n-blue-11"
                  :class="
                    filtros.producto === fila.etiqueta
                      ? 'text-n-blue-11 font-medium'
                      : ''
                  "
                  @click="abrirDetalleProducto(fila.etiqueta)"
                >
                  {{ fila.etiqueta }}
                </button>
              </template>
            </TablaIndicador>
            <p
              v-if="datos.sin_producto"
              class="mt-3 text-xs text-n-slate-11"
              data-testid="sin-producto"
            >
              {{
                t('HELIC3_INDICADORES.GARANTIAS.NO_PRODUCT_COUNT', {
                  cantidad: formato(datos.sin_producto),
                })
              }}
            </p>
          </BloqueIndicador>
          <BloqueIndicador
            :titulo="t('HELIC3_INDICADORES.GARANTIAS.BY_PRODUCT_CHART')"
            :subtitulo="
              t('HELIC3_INDICADORES.GARANTIAS.BY_PRODUCT_CHART_SUBTITLE')
            "
          >
            <HorizontalBarChart
              :items="barrasProducto"
              :value-label="t('HELIC3_INDICADORES.GARANTIAS.COUNT')"
              :selected="filtros.producto || null"
              :aria-label="t('HELIC3_INDICADORES.GARANTIAS.BY_PRODUCT_CHART')"
              @select="seleccionarProducto"
            />
          </BloqueIndicador>
        </div>

        <!-- Detalle de clientes y casos (mockup v12): paginado, ordenado por
        urgencia (vencidos primero, solucionados al final). "Ver caso" abre la
        conversacion real, no un modal. -->
        <div
          class="rounded-xl outline outline-1 outline-n-weak bg-n-solid-1 overflow-hidden"
        >
          <div
            class="flex items-start justify-between gap-3 px-4 py-4 border-b border-n-weak"
          >
            <div>
              <p class="font-semibold text-n-slate-12">
                {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.TITLE') }}
              </p>
              <p class="mt-1 text-xs text-n-slate-11">
                {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.SUBTITLE') }}
              </p>
            </div>
          </div>
          <div v-if="cargandoCasos && !casos" class="flex justify-center py-8">
            <Spinner :size="24" />
          </div>
          <template v-else-if="casos">
            <div class="overflow-x-auto">
              <table class="w-full min-w-[48rem] text-sm">
                <thead class="text-xs text-n-slate-11">
                  <tr>
                    <th class="px-4 py-2 text-left font-medium">
                      {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.COL_CLIENT') }}
                    </th>
                    <th class="px-4 py-2 text-left font-medium">
                      {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.COL_CENTER') }}
                    </th>
                    <th class="px-4 py-2 text-left font-medium">
                      {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.COL_STAGE') }}
                    </th>
                    <th class="px-4 py-2 text-left font-medium">
                      {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.COL_PROCESS') }}
                    </th>
                    <th class="px-4 py-2 text-left font-medium">
                      {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.COL_DUE') }}
                    </th>
                    <th class="px-4 py-2" />
                  </tr>
                </thead>
                <tbody>
                  <tr
                    v-for="fila in casos.casos"
                    :key="fila.id"
                    class="border-t border-n-weak"
                  >
                    <td class="px-4 py-3">
                      <span class="text-n-brand">
                        #{{ fila.numero_radicado }}
                      </span>
                      <span class="block mt-0.5 text-n-slate-12">
                        {{
                          fila.cliente ||
                          t('HELIC3_INDICADORES.GARANTIAS.CASES.NO_CLIENT')
                        }}
                      </span>
                    </td>
                    <td class="px-4 py-3 text-n-slate-11">
                      {{ fila.centro_operacion || '—' }}
                    </td>
                    <td class="px-4 py-3 text-n-slate-11">
                      {{
                        t(
                          `HELIC3_INDICADORES.GARANTIAS.CASES.STAGE_${fila.etapa.toUpperCase()}`
                        )
                      }}
                    </td>
                    <td class="px-4 py-3 text-n-slate-11">
                      {{ fila.proceso || '—' }}
                    </td>
                    <td class="px-4 py-3">
                      <span :class="colorVencimiento(fila.vencimiento.estado)">
                        {{ textoVencimiento(fila) }}
                      </span>
                    </td>
                    <td class="px-4 py-3 text-right whitespace-nowrap">
                      <router-link
                        v-if="conversacionUrlDe(fila)"
                        :to="conversacionUrlDe(fila)"
                        class="text-n-brand hover:underline"
                      >
                        {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.VIEW_CASE') }}
                      </router-link>
                    </td>
                  </tr>
                  <tr v-if="!casos.casos.length">
                    <td
                      colspan="6"
                      class="px-4 py-8 text-sm text-center text-n-slate-11"
                    >
                      {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.EMPTY') }}
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
            <div
              class="flex flex-wrap items-center justify-between gap-3 px-4 py-3 border-t border-n-weak text-xs text-n-slate-11"
            >
              <p>
                {{
                  t('HELIC3_INDICADORES.GARANTIAS.CASES.TOTAL', {
                    total: casos.total,
                  })
                }}
              </p>
              <div class="flex items-center gap-3">
                <Button
                  :label="t('HELIC3_INDICADORES.GARANTIAS.CASES.PREV')"
                  variant="ghost"
                  color="slate"
                  size="xs"
                  :disabled="casos.pagina <= 1 || cargandoCasos"
                  @click="irAPagina(casos.pagina - 1)"
                />
                <span>{{ casos.pagina }} / {{ casos.paginas }}</span>
                <Button
                  :label="t('HELIC3_INDICADORES.GARANTIAS.CASES.NEXT')"
                  variant="ghost"
                  color="slate"
                  size="xs"
                  :disabled="casos.pagina >= casos.paginas || cargandoCasos"
                  @click="irAPagina(casos.pagina + 1)"
                />
              </div>
            </div>
          </template>
        </div>
      </template>
    </template>

    <DetalleProductoModal
      ref="detalleProductoRef"
      :filtros="filtrosSinProducto"
    />
  </div>
</template>

<style scoped>
/* Revision de Jhan (PR #123): Select.vue es upstream puro, no se toca (la
   unica excepcion del fork es config/routes.rb). El root de components-next/
   select/Select.vue trae w-fit; en este panel de filtros debe llenar su
   celda de la grilla. Mismo patron ya usado en PqrNuevaPage.vue (#124). */
:deep(.w-fit.relative),
:deep(.w-fit.relative select) {
  width: 100%;
}
</style>
