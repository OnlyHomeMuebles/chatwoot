import { mount, flushPromises } from '@vue/test-utils';
import GarantiasTab from '../GarantiasTab.vue';

// IND-23: "Centro de operación" por tienda, desplegable tienda -> trimestre
// -> mes, y "Ratio por tienda" que filtra la pestaña en el nivel de tiendas.
const { dispatch, fetchGarantias, catalogosRef } = vi.hoisted(() => ({
  dispatch: vi.fn().mockResolvedValue(),
  fetchGarantias: vi.fn().mockResolvedValue(),
  catalogosRef: { value: {} },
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
  kpis: { garantias: 3, solucionadas: 1, en_proceso: 2, facturas: 50 },
  anios_disponibles: [ANIO_ACTUAL],
  mensual: [],
  trimestral: [],
  por_centro: [
    {
      etiqueta: 'OM CALI SUR',
      valor: 'om cali sur',
      cantidad: 2,
      facturas: 50,
      ratio: 4,
    },
    { etiqueta: null, valor: null, cantidad: 1, facturas: 0, ratio: 0 },
  ],
  centro_por_mes: [
    {
      centro: 'om cali sur',
      periodo: `${ANIO_ACTUAL}-01`,
      cantidad: 1,
      facturas: 40,
    },
    {
      centro: 'om cali sur',
      periodo: `${ANIO_ACTUAL}-04`,
      cantidad: 1,
      facturas: 10,
    },
    { centro: null, periodo: `${ANIO_ACTUAL}-02`, cantidad: 1, facturas: 0 },
  ],
  centros_disponibles: [{ valor: 'om cali sur', etiqueta: 'OM CALI SUR' }],
  por_motivo: [],
  por_detalle: [],
  por_proceso: [],
  por_producto: [],
  motivo_por_trimestre: [],
  motivo_por_mes: [],
  detalle_por_trimestre: [],
  detalle_por_mes: [],
});

const tablaCentro = wrapper =>
  wrapper
    .findAll('table')
    .find(tabla =>
      tabla
        .text()
        .match(
          /GARANTIAS\.STORE_COLUMN|GARANTIAS\.QUARTER_COLUMN.*Ene|FILTERS\.MONTH.*(Enero|Abril)/
        )
    );
const botonCon = (wrapper, texto) =>
  wrapper.findAll('button').find(boton => boton.text() === texto);

describe('GarantiasTab.vue · Centro de operación (IND-23)', () => {
  beforeEach(() => {
    fetchGarantias.mockClear();
    garantiasRef = indicadores();
  });

  it('nivel tiendas: una fila por tienda, "Sin tienda" y el Total igual a las tarjetas', () => {
    const wrapper = mount(GarantiasTab);
    const tabla = tablaCentro(wrapper);

    expect(tabla.text()).toContain('OM CALI SUR');
    expect(tabla.text()).toContain('HELIC3_INDICADORES.GARANTIAS.NO_STORE');
    const total = tabla.find('tfoot').exists()
      ? tabla.find('tfoot')
      : tabla.findAll('tr').at(-1);
    expect(total.text()).toContain('3');
    expect(total.text()).toContain('50');
    expect(total.text()).toContain('6%');
  });

  it('clic en una tienda la despliega por trimestre, y un trimestre por mes', async () => {
    const wrapper = mount(GarantiasTab);

    await botonCon(wrapper, 'OM CALI SUR').trigger('click');
    let tabla = tablaCentro(wrapper);
    expect(tabla.find('th').text()).toBe(
      'HELIC3_INDICADORES.GARANTIAS.QUARTER_COLUMN'
    );
    expect(tabla.text()).toContain('T1 (Ene–Mar)');
    expect(tabla.text()).toContain('T2 (Abr–Jun)');
    expect(wrapper.text()).toContain(
      'HELIC3_INDICADORES.GARANTIAS.BY_CENTER · OM CALI SUR'
    );

    await botonCon(wrapper, 'T2 (Abr–Jun)').trigger('click');
    tabla = tablaCentro(wrapper);
    expect(tabla.find('th').text()).toBe('HELIC3_INDICADORES.FILTERS.MONTH');
    expect(tabla.text()).toContain('Abril');
    expect(tabla.text()).not.toContain('Enero');
    expect(wrapper.text()).toContain(
      'HELIC3_INDICADORES.GARANTIAS.BY_CENTER · OM CALI SUR · T2 (Abr–Jun)'
    );

    await botonCon(wrapper, 'OM CALI SUR').trigger('click');
    expect(tablaCentro(wrapper).find('th').text()).toBe(
      'HELIC3_INDICADORES.GARANTIAS.QUARTER_COLUMN'
    );

    await botonCon(
      wrapper,
      'HELIC3_INDICADORES.GARANTIAS.BACK_TO_STORES'
    ).trigger('click');
    expect(tablaCentro(wrapper).find('th').text()).toBe(
      'HELIC3_INDICADORES.GARANTIAS.STORE_COLUMN'
    );
  });

  it('"Sin tienda" también se despliega con sus meses sin tienda', async () => {
    const wrapper = mount(GarantiasTab);

    await botonCon(wrapper, 'HELIC3_INDICADORES.GARANTIAS.NO_STORE').trigger(
      'click'
    );

    const tabla = tablaCentro(wrapper);
    expect(tabla.text()).toContain('T1 (Ene–Mar)');
    expect(tabla.text()).not.toContain('T2 (Abr–Jun)');
  });

  it('en el nivel de tiendas, clic en una barra filtra la pestaña; otro clic lo quita', async () => {
    const wrapper = mount(GarantiasTab);
    fetchGarantias.mockClear();
    const barraCali = () =>
      wrapper
        .findAll('[data-testid="barra-horizontal"]')
        .find(barra => barra.text().includes('OM CALI SUR'));

    await barraCali().trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      centro_operacion: 'om cali sur',
    });

    await barraCali().trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({ anio: ANIO_ACTUAL });
  });

  it('"Limpiar filtros" vuelve al nivel de tiendas', async () => {
    const wrapper = mount(GarantiasTab);

    await botonCon(wrapper, 'OM CALI SUR').trigger('click');
    await botonCon(wrapper, 'HELIC3_INDICADORES.FILTERS.CLEAR').trigger(
      'click'
    );

    expect(tablaCentro(wrapper).find('th').text()).toBe(
      'HELIC3_INDICADORES.GARANTIAS.STORE_COLUMN'
    );
  });
});
