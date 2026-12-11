import { mount, flushPromises } from '@vue/test-utils';
import GarantiasTab from '../GarantiasTab.vue';

// IND-25: "Garantías por motivo" y "Detalle tipificado" como el Dash CX.
const { dispatch, fetchGarantias, catalogosRef } = vi.hoisted(() => ({
  dispatch: vi.fn().mockResolvedValue(),
  fetchGarantias: vi.fn().mockResolvedValue(),
  catalogosRef: {
    value: {
      motivos_garantia: [{ id: 2, nombre: 'Calidad' }],
      detalles_tipificados: [{ id: 9, nombre: 'Tela motosa' }],
    },
  },
}));

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: () => catalogosRef,
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

let garantiasRef;

vi.mock('dashboard/store/helic3/indicadores', () => ({
  useIndicadoresStore: () => ({
    get getGarantias() {
      return garantiasRef;
    },
    get getUIFlags() {
      return { isFetchingGarantias: false };
    },
    fetchGarantias,
  }),
}));

const ANIO_ACTUAL = new Date().getFullYear();

const indicadores = () => ({
  kpis: { garantias: 3, solucionadas: 0, en_proceso: 3, productos: 5 },
  anios_disponibles: [ANIO_ACTUAL],
  mensual: [],
  trimestral: [],
  por_centro: [],
  centro_por_mes: [],
  centros_disponibles: [],
  por_motivo: [],
  por_detalle: [],
  por_proceso: [],
  por_producto: [],
  sin_producto: 0,
  productos_disponibles: [],
  motivo_por_trimestre: [
    { motivo: null, t1: 1, t2: 0, t3: 0, t4: 0, total: 1 },
    { motivo: 'Calidad', t1: 3, t2: 0, t3: 1, t4: 0, total: 4 },
  ],
  motivo_por_mes: [
    { motivo: 'Calidad', periodo: `${ANIO_ACTUAL}-01`, cantidad: 2 },
    { motivo: 'Calidad', periodo: `${ANIO_ACTUAL}-02`, cantidad: 1 },
    { motivo: 'Calidad', periodo: `${ANIO_ACTUAL}-07`, cantidad: 1 },
    { motivo: null, periodo: `${ANIO_ACTUAL}-01`, cantidad: 1 },
  ],
  detalle_por_trimestre: [
    { detalle: 'Tela motosa', t1: 4, t2: 0, t3: 0, t4: 0, total: 4 },
    { detalle: null, t1: 0, t2: 0, t3: 1, t4: 0, total: 1 },
  ],
  detalle_por_mes: [],
});

const bloque = (wrapper, titulo) =>
  wrapper
    .findAll('section, div')
    .filter(nodo => nodo.find('table').exists() && nodo.text().includes(titulo))
    .at(-1);
const matriz = (wrapper, titulo) => bloque(wrapper, titulo).find('table');
const MOTIVO = 'HELIC3_INDICADORES.GARANTIAS.MOTIVE_QUARTER';
const DETALLE = 'HELIC3_INDICADORES.GARANTIAS.DETAIL_QUARTER';

describe('GarantiasTab.vue · Motivo y Detalle tipificado (IND-25)', () => {
  beforeEach(() => {
    fetchGarantias.mockClear();
    garantiasRef = indicadores();
  });

  it('solo los trimestres con datos, orden por total, "Sin motivo" y Total igual a los productos', () => {
    const wrapper = mount(GarantiasTab);
    const tabla = matriz(wrapper, MOTIVO);

    const encabezados = tabla.findAll('th').map(th => th.text());
    expect(encabezados).toEqual([
      'HELIC3_INDICADORES.GARANTIAS.MOTIVE_COLUMN',
      'T1 (Ene–Mar)',
      'T3 (Jul–Sep)',
      'HELIC3_INDICADORES.GARANTIAS.TOTAL_COLUMN',
    ]);
    const filas = tabla
      .findAll('tbody tr')
      .map(tr => tr.findAll('td').map(td => td.text()));
    expect(filas).toEqual([
      ['Calidad', '3', '1', '4'],
      ['HELIC3_INDICADORES.GARANTIAS.NO_MOTIVE', '1', '', '1'],
      ['HELIC3_INDICADORES.GARANTIAS.TOTAL_COLUMN', '4', '1', '5'],
    ]);
  });

  it('el encabezado del trimestre abre sus meses y "← Trimestres" vuelve', async () => {
    const wrapper = mount(GarantiasTab);

    await matriz(wrapper, MOTIVO)
      .find('[data-testid="abrir-trimestre"]')
      .trigger('click');
    expect(
      matriz(wrapper, MOTIVO)
        .findAll('th')
        .map(th => th.text())
    ).toEqual([
      'HELIC3_INDICADORES.GARANTIAS.MOTIVE_COLUMN',
      'Enero',
      'Febrero',
      'HELIC3_INDICADORES.GARANTIAS.TOTAL_COLUMN',
    ]);

    await bloque(wrapper, MOTIVO)
      .findAll('button')
      .find(
        boton =>
          boton.text() === 'HELIC3_INDICADORES.GARANTIAS.BACK_TO_QUARTERS'
      )
      .trigger('click');
    expect(matriz(wrapper, MOTIVO).text()).toContain('T3 (Jul–Sep)');
  });

  it('gráfica de motivos: sin trimestre abierto abre el trimestre; con él abierto filtra el motivo', async () => {
    const wrapper = mount(GarantiasTab);
    await flushPromises();
    fetchGarantias.mockClear();

    await bloque(wrapper, MOTIVO)
      .find('[data-testid="grupo-categoria"]')
      .trigger('click');
    expect(matriz(wrapper, MOTIVO).text()).toContain('Enero');
    expect(fetchGarantias).not.toHaveBeenCalled();

    const barraCalidad = () =>
      bloque(wrapper, MOTIVO).find('[data-serie="Calidad"]');
    await barraCalidad().trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      motivo_garantia_id: 2,
    });

    await barraCalidad().trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({ anio: ANIO_ACTUAL });
  });

  it('"Detalle tipificado" es una barra horizontal por detalle; clic filtra y otro clic lo quita', async () => {
    const wrapper = mount(GarantiasTab);
    await flushPromises();
    const barras = () =>
      bloque(wrapper, DETALLE).findAll('[data-testid="barra-horizontal"]');

    expect(barras()).toHaveLength(2);
    await barras()
      .find(barra => barra.text().includes('Tela motosa'))
      .trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      detalle_tipificado_id: 9,
    });

    await barras()
      .find(barra => barra.text().includes('Tela motosa'))
      .trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({ anio: ANIO_ACTUAL });
  });

  it('"Sin detalle" se ve en la gráfica pero no filtra', async () => {
    const wrapper = mount(GarantiasTab);
    await flushPromises();
    fetchGarantias.mockClear();

    await bloque(wrapper, DETALLE)
      .findAll('[data-testid="barra-horizontal"]')
      .find(barra => !barra.text().includes('Tela motosa'))
      .trigger('click');
    await flushPromises();

    expect(fetchGarantias).not.toHaveBeenCalled();
  });
});
