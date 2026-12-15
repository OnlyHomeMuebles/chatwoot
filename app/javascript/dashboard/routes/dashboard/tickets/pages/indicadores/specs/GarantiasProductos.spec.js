import { defineComponent, h } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import GarantiasTab from '../GarantiasTab.vue';

// IND-24: Productos como el Dash CX -- selector con búsqueda, clic en una
// fila abre "Detalle: {producto}", clic en una barra filtra, y los productos
// sin nombre real se cuentan aparte.
const { dispatch, fetchGarantias, catalogosRef, abrir } = vi.hoisted(() => ({
  dispatch: vi.fn().mockResolvedValue(),
  fetchGarantias: vi.fn().mockResolvedValue(),
  catalogosRef: { value: {} },
  abrir: vi.fn(),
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

const DetalleProductoModalStub = defineComponent({
  setup(_, { expose }) {
    expose({ abrir });
    return () => h('div');
  },
});

const ANIO_ACTUAL = new Date().getFullYear();

const indicadores = () => ({
  kpis: { garantias: 6, solucionadas: 1, en_proceso: 5, facturas: 0 },
  anios_disponibles: [ANIO_ACTUAL],
  mensual: [],
  trimestral: [],
  por_centro: [],
  centro_por_mes: [],
  centros_disponibles: [],
  por_motivo: [],
  por_detalle: [],
  por_proceso: [],
  por_producto: [
    { etiqueta: 'Cama Sion', cantidad: 4 },
    { etiqueta: 'Nochero Sion', cantidad: 2 },
  ],
  sin_producto: 364,
  productos_disponibles: ['Cama Sion', 'Nochero Sion'],
  motivo_por_trimestre: [],
  motivo_por_mes: [],
  detalle_por_trimestre: [],
  detalle_por_mes: [],
});

const montar = () =>
  mount(GarantiasTab, {
    global: { stubs: { DetalleProductoModal: DetalleProductoModalStub } },
  });

describe('GarantiasTab.vue · Productos (IND-24)', () => {
  beforeEach(() => {
    fetchGarantias.mockClear();
    abrir.mockClear();
    garantiasRef = indicadores();
  });

  it('el filtro Producto es un selector con búsqueda con los productos del año', () => {
    const wrapper = montar();

    const selector = wrapper.findComponent(ComboBox);
    expect(selector.props('options').map(opcion => opcion.value)).toEqual([
      '',
      'Cama Sion',
      'Nochero Sion',
    ]);
  });

  it('elegir un producto en el selector pide los indicadores de inmediato', async () => {
    const wrapper = montar();
    await flushPromises();
    fetchGarantias.mockClear();

    wrapper.findComponent(ComboBox).vm.$emit('update:modelValue', 'Cama Sion');
    await flushPromises();

    expect(fetchGarantias).toHaveBeenCalledWith({
      anio: ANIO_ACTUAL,
      producto: 'Cama Sion',
    });
  });

  it('clic en una fila abre el detalle del producto, sin filtrar', async () => {
    const wrapper = montar();
    await flushPromises();
    fetchGarantias.mockClear();

    await wrapper
      .findAll('button')
      .find(boton => boton.text() === 'Cama Sion')
      .trigger('click');
    await flushPromises();

    expect(abrir).toHaveBeenCalledWith('Cama Sion');
    expect(fetchGarantias).not.toHaveBeenCalled();
  });

  it('clic en una barra filtra el producto; otro clic lo quita', async () => {
    const wrapper = montar();
    await flushPromises();
    const barra = () =>
      wrapper
        .findAll('[data-testid="barra-horizontal"]')
        .find(elemento => elemento.text().includes('Nochero Sion'));

    await barra().trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({
      anio: ANIO_ACTUAL,
      producto: 'Nochero Sion',
    });

    await barra().trigger('click');
    await flushPromises();
    expect(fetchGarantias).toHaveBeenLastCalledWith({ anio: ANIO_ACTUAL });
  });

  it('los productos sin nombre real se cuentan aparte, no son una fila del ranking', () => {
    const wrapper = montar();

    expect(wrapper.find('[data-testid="sin-producto"]').text()).toBe(
      'HELIC3_INDICADORES.GARANTIAS.NO_PRODUCT_COUNT'
    );
    const filas = wrapper
      .findAll('table')
      .find(tabla => tabla.text().includes('Cama Sion'))
      .findAll('tbody tr');
    expect(filas.map(fila => fila.text())).not.toContain(
      expect.stringContaining('364')
    );
  });
});
