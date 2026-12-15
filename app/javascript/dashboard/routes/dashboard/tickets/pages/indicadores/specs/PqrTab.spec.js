import { shallowMount, mount, flushPromises } from '@vue/test-utils';
import Button from 'dashboard/components-next/button/Button.vue';
import HorizontalBarChart from 'dashboard/components-next/helic3/HorizontalBarChart.vue';
import ComboBarLineChart from 'dashboard/components-next/helic3/ComboBarLineChart.vue';
import PqrTab from '../PqrTab.vue';

// vi.mock(...) se iza (hoisted) al tope del archivo; vi.hoisted() es la forma
// documentada de compartir con seguridad un mock entre esa fabrica y el resto
// del archivo (mismo patron de GarantiasTab.spec.js).
const { dispatch, fetchPqr, catalogosRef, agentesRef } = vi.hoisted(() => ({
  dispatch: vi.fn().mockResolvedValue(),
  fetchPqr: vi.fn().mockResolvedValue(),
  catalogosRef: {
    value: {
      tipos: [{ id: 1, nombre: 'Reclamo' }],
      motivos_pqr: [{ id: 2, nombre: 'Calidad' }],
      resultados: [{ id: 5, nombre: 'Procede garantía' }],
    },
  },
  agentesRef: { value: [{ id: 3, name: 'Juan' }] },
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
let uiFlagsRef;

vi.mock('dashboard/store/helic3/indicadores', () => ({
  useIndicadoresStore: () => ({
    get getPqr() {
      return pqrRef;
    },
    get getUIFlags() {
      return uiFlagsRef;
    },
    fetchPqr,
  }),
}));

const ANIO_ACTUAL = new Date().getFullYear();

const indicadoresVacios = () => ({
  kpis: {
    radicadas: 0,
    respondidas: 0,
    pendientes: 0,
    pct_respondidas: null,
    dentro_plazo: 0,
    vencidas_sin_responder: 0,
    pct_cumplimiento: null,
  },
  mensual: [],
  trimestral: [],
  motivo_por_trimestre: [],
  por_motivo: [],
  por_tipo: [],
  por_categoria: [],
  por_resultado: [],
  por_responsable: [],
});

describe('PqrTab.vue (IND-02)', () => {
  beforeEach(() => {
    dispatch.mockClear();
    fetchPqr.mockClear();
    pqrRef = null;
    uiFlagsRef = { isFetchingPqr: false };
  });

  // IND-26: un solo año a la vez (el actual por defecto); sin un tipo marcado
  // como derecho de petición en el catálogo, sin filtro de tipo.
  it('al montar, trae catalogos y agentes, y pide los indicadores del año en curso', async () => {
    shallowMount(PqrTab);
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('tickets/getCatalogos');
    expect(dispatch).toHaveBeenCalledWith('agents/get');
    expect(fetchPqr).toHaveBeenCalledWith({ anio: ANIO_ACTUAL });
  });

  it('no muestra tarjetas ni el aviso de vacio mientras esta cargando', () => {
    uiFlagsRef = { isFetchingPqr: true };
    const wrapper = shallowMount(PqrTab);

    expect(wrapper.text()).not.toContain('HELIC3_INDICADORES.EMPTY');
    expect(wrapper.text()).not.toContain('HELIC3_INDICADORES.PQR.KPI_TOTAL');
  });

  it('CA: muestra el aviso de "sin datos" cuando el filtro no trae PQR', () => {
    pqrRef = indicadoresVacios();
    const wrapper = shallowMount(PqrTab);

    expect(wrapper.text()).toContain('HELIC3_INDICADORES.EMPTY');
  });

  it('muestra las tarjetas con los kpis que trae el servidor, incluyendo los porcentajes', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: {
        radicadas: 10,
        respondidas: 6,
        pendientes: 4,
        pct_respondidas: 60.0,
        dentro_plazo: 5,
        vencidas_sin_responder: 2,
        pct_cumplimiento: 83.3,
      },
    };
    const wrapper = mount(PqrTab);

    expect(wrapper.text()).toContain('10');
    expect(wrapper.text()).toContain('60%');
    expect(wrapper.text()).toContain('83,3%');
  });

  it('sin respondidas, pct_cumplimiento nulo se muestra como guion, no 0%', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 1, pendientes: 1 },
    };
    const wrapper = mount(PqrTab);

    expect(wrapper.text()).toContain('—');
  });

  it('muestra un aviso de error con boton de reintentar cuando el fetch falla, y reintentar vuelve a pedir', async () => {
    fetchPqr.mockRejectedValueOnce(new Error('500'));
    const wrapper = shallowMount(PqrTab);
    await flushPromises();

    expect(wrapper.text()).toContain('HELIC3_INDICADORES.ERROR');
    const reintentar = wrapper
      .findAllComponents(Button)
      .find(boton => boton.props('label') === 'HELIC3_INDICADORES.RETRY');
    expect(reintentar).toBeTruthy();

    fetchPqr.mockClear();
    fetchPqr.mockResolvedValueOnce();
    await reintentar.vm.$emit('click');

    expect(fetchPqr).toHaveBeenCalledTimes(1);
  });

  // Mismo patron N3 de GarantiasTab.vue: el backend devuelve etiqueta/motivo
  // null en vez de texto quemado en español.
  it('traduce un responsable nulo como "Sin asignar" (TICKETS.UNASSIGNED)', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 1, pendientes: 1 },
      por_responsable: [{ etiqueta: null, cantidad: 1 }],
    };
    const wrapper = shallowMount(PqrTab);

    expect(wrapper.text()).toContain('TICKETS.UNASSIGNED');
  });

  it('traduce un resultado nulo con la clave NO_RESULT', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 1, pendientes: 1 },
      por_resultado: [{ etiqueta: null, cantidad: 1 }],
    };
    const wrapper = shallowMount(PqrTab);

    expect(wrapper.text()).toContain('HELIC3_INDICADORES.PQR.NO_RESULT');
  });

  // Caso real encontrado en datos sembrados: tipo/categoria son opcionales en
  // el ticket -- una etiqueta nula no debe quedar en blanco en la tabla.
  it('traduce un tipo o categoria nulos con NO_TYPE/NO_CATEGORY', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 1, pendientes: 1 },
      por_tipo: [{ etiqueta: null, cantidad: 1 }],
      por_categoria: [{ etiqueta: null, cantidad: 1 }],
    };
    const wrapper = shallowMount(PqrTab);

    expect(wrapper.text()).toContain('HELIC3_INDICADORES.PQR.NO_TYPE');
    expect(wrapper.text()).toContain('HELIC3_INDICADORES.PQR.NO_CATEGORY');
  });

  // Click-to-filter: hundir un tipo/categoría/resultado/responsable (con su id)
  // filtra todo el tablero por él, igual que "producto" en Garantías.
  it('al hundir un tipo, filtra el tablero por su tipo_id', async () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 3 },
      por_tipo: [{ etiqueta: 'Reclamo', valor: 7, cantidad: 3 }],
    };
    const wrapper = mount(PqrTab);
    await flushPromises();
    fetchPqr.mockClear();

    const boton = wrapper
      .findAll('button')
      .find(btn => btn.text() === 'Reclamo');
    await boton.trigger('click');
    await flushPromises();

    expect(fetchPqr).toHaveBeenCalledWith({ anio: ANIO_ACTUAL, tipo_id: 7 });
  });

  // Drill-down (como Garantías/Devoluciones): clickear un trimestre del gráfico
  // de colores lo despliega por mes, sin pedir nada al backend (motivo_por_mes
  // viaja completo en la misma respuesta).
  it('al hundir un trimestre de "Motivo por trimestre", lo despliega por mes', async () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 3 },
      motivo_por_trimestre: [
        { motivo: 'Calidad', t1: 2, t2: 1, t3: 0, t4: 0, total: 3 },
      ],
      motivo_por_mes: [
        { motivo: 'Calidad', periodo: '2026-02', cantidad: 1 },
        { motivo: 'Calidad', periodo: '2026-01', cantidad: 1 },
      ],
    };
    const wrapper = mount(PqrTab);
    await flushPromises();

    const grupoT1 = wrapper
      .findAll('g')
      .find(g => g.text().trim().startsWith('T1'));
    expect(grupoT1).toBeTruthy();
    await grupoT1.trigger('click');

    expect(wrapper.text()).toContain('Enero');
    expect(wrapper.text()).toContain('Febrero');
    expect(wrapper.text()).toContain('HELIC3_INDICADORES.PQR.BACK_TO_QUARTERS');
  });

  // IND grupo B: además de la gráfica mensual, hay una segunda gráfica "por motivo"
  // (espejo del Dash CX). IND-26: la mensual es barras + línea y la de motivos,
  // barras horizontales.
  it('muestra una segunda gráfica "por motivo" además de la mensual', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 3 },
      mensual: [
        { periodo: '2026-01', cantidad: 3, respondidas: 0, pendientes: 3 },
      ],
      por_motivo: [
        { etiqueta: 'Calidad', cantidad: 2 },
        { etiqueta: 'Entrega', cantidad: 1 },
      ],
    };
    const wrapper = mount(PqrTab);

    expect(wrapper.findAllComponents(ComboBarLineChart)).toHaveLength(1);
    expect(wrapper.findAllComponents(HorizontalBarChart)).toHaveLength(1);
    expect(wrapper.text()).toContain('HELIC3_INDICADORES.PQR.MOTIVE_CHART');
  });

  it('motivo_por_trimestre: muestra cada trimestre y el total', () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: { ...indicadoresVacios().kpis, radicadas: 3, respondidas: 3 },
      motivo_por_trimestre: [
        { motivo: 'Calidad', t1: 2, t2: 0, t3: 0, t4: 0, total: 2 },
      ],
    };
    const wrapper = mount(PqrTab);

    expect(wrapper.text()).toContain('Calidad');
    expect(wrapper.text()).toContain('T1');
  });

  // Drill-down del "Detalle trimestral" (el total por trimestre, distinto de
  // "Motivo por trimestre"): hundir un trimestre despliega sus meses en una
  // gráfica combo, sin pedir nada al backend (datos.mensual ya viaja completo).
  it('al hundir un trimestre de "Detalle trimestral", despliega sus meses y la gráfica; volver a hundirlo la cierra', async () => {
    pqrRef = {
      ...indicadoresVacios(),
      kpis: {
        ...indicadoresVacios().kpis,
        radicadas: 3,
        respondidas: 2,
        pendientes: 1,
      },
      trimestral: [
        { periodo: '2026-T1', cantidad: 3, respondidas: 2, pendientes: 1 },
      ],
      mensual: [
        { periodo: '2026-01', cantidad: 2, respondidas: 1, pendientes: 1 },
        { periodo: '2026-02', cantidad: 1, respondidas: 1, pendientes: 0 },
      ],
    };
    const wrapper = mount(PqrTab);
    await flushPromises();

    // antes del click solo está la gráfica de "Peticiones por mes" (IND-26)
    expect(wrapper.findAllComponents(ComboBarLineChart)).toHaveLength(1);

    const botonTrimestre = wrapper
      .findAll('button')
      .find(btn => btn.text() === 'T1 (Ene–Mar)');
    expect(botonTrimestre).toBeTruthy();
    await botonTrimestre.trigger('click');

    // aparece el detalle con el título y la gráfica de los meses del trimestre
    expect(wrapper.text()).toContain(
      'HELIC3_INDICADORES.PQR.QUARTER_DETAIL_TITLE'
    );
    expect(wrapper.findAllComponents(ComboBarLineChart)).toHaveLength(2);

    // volver a hundir el mismo trimestre lo cierra (toggle)
    await botonTrimestre.trigger('click');
    expect(wrapper.findAllComponents(ComboBarLineChart)).toHaveLength(1);
  });

  it('el selector de mes muestra nombres de mes, no numeros', () => {
    const wrapper = mount(PqrTab);

    const selectorMes = wrapper.find(
      'select[aria-label="HELIC3_INDICADORES.FILTERS.MONTH"]'
    );
    const opcionesDeMes = selectorMes
      .findAll('option')
      .map(opcion => opcion.text());

    expect(opcionesDeMes).toContain('Enero');
    expect(opcionesDeMes).not.toContain('1');
  });

  it('el selector de responsable lista los agentes de la cuenta', () => {
    const wrapper = mount(PqrTab);

    const selectorResponsable = wrapper.find(
      'select[aria-label="HELIC3_INDICADORES.FILTERS.RESPONSIBLE"]'
    );
    const opciones = selectorResponsable
      .findAll('option')
      .map(opcion => opcion.text());

    expect(opciones).toContain('Juan');
  });

  // IND grupo B (espejo Dash CX): el filtro "respuesta" es por el RESULTADO de la petición
  // (catálogo Resultado del CRM), no por respondida/pendiente.
  it('el selector de respuesta ofrece los resultados del catálogo', () => {
    const wrapper = mount(PqrTab);

    const selectorRespuesta = wrapper.find(
      'select[aria-label="HELIC3_INDICADORES.FILTERS.RESPONSE"]'
    );
    const opciones = selectorRespuesta
      .findAll('option')
      .map(opcion => opcion.text());

    expect(opciones).toContain('Procede garantía');
  });

  it('limpiar filtros vuelve a pedir los indicadores del año en curso', async () => {
    pqrRef = indicadoresVacios();
    const wrapper = mount(PqrTab);
    await flushPromises();

    const selectorMes = wrapper.find(
      'select[aria-label="HELIC3_INDICADORES.FILTERS.MONTH"]'
    );
    await selectorMes.setValue('3');
    await flushPromises();
    fetchPqr.mockClear();

    const limpiar = wrapper
      .findAllComponents(Button)
      .find(
        boton => boton.props('label') === 'HELIC3_INDICADORES.FILTERS.CLEAR'
      );
    await limpiar.vm.$emit('click');
    await flushPromises();

    expect(fetchPqr).toHaveBeenCalledWith({ anio: ANIO_ACTUAL });
  });
});
