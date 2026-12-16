import { mount, flushPromises } from '@vue/test-utils';
import Select from 'dashboard/components-next/select/Select.vue';
import KpiCard from 'dashboard/components-next/helic3/KpiCard.vue';
import ComboBarLineChart from 'dashboard/components-next/helic3/ComboBarLineChart.vue';
import PqrTab from '../PqrTab.vue';

// IND-26: "Derechos de Petición" como el Dash CX.
const { dispatch, fetchPqr, catalogosRef, agentesRef } = vi.hoisted(() => ({
  dispatch: vi.fn().mockResolvedValue(),
  fetchPqr: vi.fn().mockResolvedValue(),
  catalogosRef: {
    value: {
      tipos: [
        { id: 1, nombre: 'Petición', derecho_peticion: true },
        { id: 4, nombre: 'Queja', derecho_peticion: false },
      ],
      motivos_pqr: [{ id: 2, nombre: 'Calidad' }],
      resultados: [],
    },
  },
  agentesRef: { value: [] },
}));

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: key => (key === 'agents/getAgents' ? agentesRef : catalogosRef),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

let pqrRef;

vi.mock('dashboard/store/helic3/indicadores', () => ({
  useIndicadoresStore: () => ({
    get getPqr() {
      return pqrRef;
    },
    get getUIFlags() {
      return { isFetchingPqr: false };
    },
    fetchPqr,
  }),
}));

const ANIO_ACTUAL = new Date().getFullYear();

const indicadores = () => ({
  kpis: {
    radicadas: 3,
    respondidas: 2,
    pendientes: 1,
    pct_respondidas: 66.7,
    dentro_plazo: 2,
    vencidas_sin_responder: 1,
    pct_cumplimiento: 100,
  },
  anios_disponibles: [ANIO_ACTUAL, ANIO_ACTUAL - 1],
  mensual: [
    {
      periodo: `${ANIO_ACTUAL}-01`,
      cantidad: 2,
      respondidas: 1,
      pendientes: 1,
      pct_respondidas: 50,
    },
    {
      periodo: `${ANIO_ACTUAL}-07`,
      cantidad: 1,
      respondidas: 1,
      pendientes: 0,
      pct_respondidas: 100,
    },
  ],
  trimestral: [],
  motivo_por_trimestre: [],
  motivo_por_mes: [],
  por_motivo: [
    { etiqueta: 'Calidad', valor: 2, cantidad: 2 },
    { etiqueta: null, valor: null, cantidad: 1 },
  ],
  por_tipo: [],
  por_categoria: [],
  por_resultado: [],
  por_responsable: [],
});

const montar = async () => {
  const wrapper = mount(PqrTab);
  await flushPromises();
  return wrapper;
};
const bloque = (wrapper, titulo) =>
  wrapper.findAll('section').find(nodo => nodo.text().includes(titulo));

describe('PqrTab.vue · Derechos de Petición (IND-26)', () => {
  beforeEach(() => {
    fetchPqr.mockClear();
    pqrRef = indicadores();
  });

  it('arranca en el año en curso y en el tipo marcado como derecho de petición, con una sola consulta', async () => {
    await montar();

    expect(fetchPqr).toHaveBeenCalledTimes(1);
    expect(fetchPqr).toHaveBeenCalledWith({ anio: ANIO_ACTUAL, tipo_id: 1 });
  });

  it('filtros en el orden del Dash CX: Mes, Motivo y Respuesta; después Año, Tipo y Responsable', async () => {
    const wrapper = await montar();

    expect(
      wrapper.findAll('select').map(select => select.attributes('aria-label'))
    ).toEqual([
      'HELIC3_INDICADORES.FILTERS.MONTH',
      'HELIC3_INDICADORES.FILTERS.MOTIVE',
      'HELIC3_INDICADORES.FILTERS.RESPONSE',
      'HELIC3_INDICADORES.FILTERS.YEAR',
      'HELIC3_INDICADORES.FILTERS.TYPE',
      'HELIC3_INDICADORES.FILTERS.RESPONSIBLE',
    ]);
  });

  it('"Todos" en Tipo muestra todos los tipos y "Limpiar filtros" vuelve al de derecho de petición', async () => {
    const wrapper = await montar();
    const tipo = wrapper.findAllComponents(Select)[4];

    tipo.vm.$emit('update:modelValue', '');
    await flushPromises();
    expect(fetchPqr).toHaveBeenLastCalledWith({ anio: ANIO_ACTUAL });

    await wrapper
      .findAll('button')
      .find(boton => boton.text() === 'HELIC3_INDICADORES.FILTERS.CLEAR')
      .trigger('click');
    await flushPromises();
    expect(fetchPqr).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      tipo_id: 1,
    });
  });

  it('tarjetas en el orden del Dash CX y el plazo legal en una segunda fila', async () => {
    const wrapper = await montar();

    expect(
      wrapper.findAllComponents(KpiCard).map(card => card.props('label'))
    ).toEqual([
      'HELIC3_INDICADORES.PQR.KPI_TOTAL',
      'HELIC3_INDICADORES.PQR.KPI_RESPONDED',
      'HELIC3_INDICADORES.PQR.KPI_PENDING',
      'HELIC3_INDICADORES.PQR.KPI_RESPONSE_RATE',
      'HELIC3_INDICADORES.PQR.KPI_ON_TIME',
      'HELIC3_INDICADORES.PQR.KPI_OVERDUE',
      'HELIC3_INDICADORES.PQR.KPI_COMPLIANCE',
    ]);
  });

  it('detalle mensual con meses por nombre, % Resp. y Total = respondidas ÷ total con un decimal', async () => {
    const wrapper = await montar();
    const filas = bloque(wrapper, 'HELIC3_INDICADORES.PQR.MONTHLY_SUBTITLE')
      .findAll('tbody tr, tfoot tr')
      .map(tr => tr.findAll('td').map(td => td.text()));

    expect(filas).toEqual([
      ['Enero', '2', '1', '1', '50%'],
      ['Julio', '1', '1', '0', '100%'],
      ['HELIC3_INDICADORES.PQR.TOTAL_COLUMN', '3', '2', '1', '66,7%'],
    ]);
  });

  it('"Peticiones por mes": barras de peticiones y % respondidas hasta 100; clic en un mes lo filtra y otro clic lo quita', async () => {
    const wrapper = await montar();
    const grafica = wrapper.findComponent(ComboBarLineChart);

    expect(grafica.props()).toMatchObject({
      categoryLabels: ['Enero', 'Julio'],
      barData: [2, 1],
      lineData: [50, 100],
      lineMax: 100,
    });

    grafica.vm.$emit('selectCategory', `${ANIO_ACTUAL}-07`);
    await flushPromises();
    expect(fetchPqr).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      mes: 7,
      tipo_id: 1,
    });

    wrapper
      .findComponent(ComboBarLineChart)
      .vm.$emit('selectCategory', `${ANIO_ACTUAL}-07`);
    await flushPromises();
    expect(fetchPqr).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      tipo_id: 1,
    });
  });

  it('"Peticiones por motivo" en barras horizontales: clic filtra el motivo, otro clic lo quita y "Sin motivo" no filtra', async () => {
    const wrapper = await montar();
    const barras = () =>
      bloque(wrapper, 'HELIC3_INDICADORES.PQR.MOTIVE_SUBTITLE').findAll(
        '[data-testid="barra-horizontal"]'
      );

    expect(barras()).toHaveLength(2);
    await barras()[0].trigger('click');
    await flushPromises();
    expect(fetchPqr).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      motivo_pqr_id: 2,
      tipo_id: 1,
    });

    await barras()[0].trigger('click');
    await flushPromises();
    expect(fetchPqr).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      tipo_id: 1,
    });

    fetchPqr.mockClear();
    await barras()[1].trigger('click');
    await flushPromises();
    expect(fetchPqr).not.toHaveBeenCalled();
  });
});
