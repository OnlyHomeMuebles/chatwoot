import { mount, flushPromises } from '@vue/test-utils';
import CargaTab from '../CargaTab.vue';

// IND-27: carga del Excel de devoluciones de dinero.
const { store } = vi.hoisted(() => ({
  store: {
    cargas: [],
    fetchCargas: vi.fn().mockResolvedValue(),
    validarArchivo: vi.fn(),
    subirArchivo: vi.fn(),
    eliminarCarga: vi.fn(),
  },
}));

vi.mock('dashboard/store/helic3/cargas', () => ({
  useCargasStore: () => ({
    ...store,
    get getCargas() {
      return store.cargas;
    },
    get getUIFlags() {
      return { isFetching: false, isSubiendo: false };
    },
  }),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

const ANIO_ACTUAL = new Date().getFullYear();

const DialogStub = {
  name: 'Dialog',
  props: ['title'],
  emits: ['confirm'],
  template: '<div class="dialogo">{{ title }}</div>',
  methods: { open() {}, close() {} },
};

const montar = () =>
  mount(CargaTab, { global: { stubs: { Dialog: DialogStub } } });

const tab = (wrapper, tipo) =>
  wrapper
    .findAll('nav button')
    .find(boton => boton.text() === `HELIC3_INDICADORES.CARGA.TIPO_${tipo}`);

const elegirArchivo = async (wrapper, nombre = 'devoluciones.xlsx') => {
  const input = wrapper.find('input[type="file"]');
  Object.defineProperty(input.element, 'files', {
    value: [new File(['x'], nombre)],
  });
  await input.trigger('change');
  await flushPromises();
};

describe('CargaTab.vue: devoluciones (IND-27)', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    store.cargas = [];
    store.validarArchivo.mockResolvedValue({
      registros: 2,
      faltantes: [],
      encontradas: [],
      cabecera: [],
    });
  });

  it('la pestaña Devoluciones está habilitada; Garantías y Peticiones no', async () => {
    const wrapper = montar();
    await flushPromises();

    expect(tab(wrapper, 'DEVOLUCIONES').attributes('disabled')).toBeUndefined();
    expect(tab(wrapper, 'GARANTIAS').attributes('disabled')).toBeDefined();
    expect(tab(wrapper, 'PETICIONES').attributes('disabled')).toBeDefined();
  });

  it('muestra las columnas del Excel de devoluciones, el año y la nota del encabezado', async () => {
    const wrapper = montar();
    await tab(wrapper, 'DEVOLUCIONES').trigger('click');

    const texto = wrapper.text();
    [
      'NOMBRE',
      'VALOR DE DEVOLUCION',
      'MES DE DEVOLUCION',
      'MES DE FACTURACION',
      'TIENDA',
      'MOTIVO',
    ].forEach(columna => expect(texto).toContain(columna));
    expect(texto).toContain('HELIC3_INDICADORES.CARGA.DEVOLUCIONES_NOTA');
    expect(wrapper.find('select').element.value).toBe(String(ANIO_ACTUAL));
  });

  it('el año no aparece en Facturas', () => {
    const wrapper = montar();

    expect(wrapper.find('select').exists()).toBe(false);
    expect(wrapper.text()).not.toContain('MES DE DEVOLUCION');
  });

  it('valida el archivo como devoluciones y lo procesa con el año elegido', async () => {
    store.subirArchivo.mockResolvedValue({ id: 9 });
    const wrapper = montar();
    await tab(wrapper, 'DEVOLUCIONES').trigger('click');
    await wrapper.find('select').setValue(String(ANIO_ACTUAL - 1));
    await elegirArchivo(wrapper);

    expect(store.validarArchivo).toHaveBeenCalledWith(
      expect.objectContaining({ tipo: 'devoluciones' })
    );
    expect(wrapper.find('.dialogo').text()).toBe(
      'HELIC3_INDICADORES.CARGA.CONFIRMAR_TITULO_DEVOLUCIONES'
    );

    wrapper.findComponent(DialogStub).vm.$emit('confirm');
    await flushPromises();

    expect(store.subirArchivo).toHaveBeenCalledWith(
      expect.objectContaining({
        tipo: 'devoluciones',
        modo: 'sobrescribir',
        anio: ANIO_ACTUAL - 1,
      })
    );
  });

  it('cambiar de tipo descarta el archivo elegido', async () => {
    const wrapper = montar();
    await tab(wrapper, 'DEVOLUCIONES').trigger('click');
    await elegirArchivo(wrapper);
    expect(wrapper.text()).toContain('devoluciones.xlsx');

    await tab(wrapper, 'FACTURAS').trigger('click');

    expect(wrapper.text()).not.toContain('devoluciones.xlsx');
  });

  it('el historial dice el tipo y el año, y cuántas tiendas no casaron', async () => {
    store.cargas = [
      {
        id: 1,
        tipo: 'devoluciones',
        anio: 2026,
        modo: 'sobrescribir',
        estado: 'completado',
        nombre_archivo: 'devoluciones.xlsx',
        filas_leidas: 3,
        filas_insertadas: 3,
        filas_actualizadas: 0,
        filas_omitidas: 0,
        errores: [],
        tiendas_sin_casar: ['TIENDA X', 'TIENDA Y'],
        created_at: '2026-12-11T10:00:00Z',
      },
    ];
    const wrapper = montar();
    await flushPromises();

    const fila = wrapper.find('tbody tr').text();
    expect(fila).toContain('HELIC3_INDICADORES.CARGA.TIPO_DEVOLUCIONES · 2026');
    expect(fila).toContain('HELIC3_INDICADORES.CARGA.TIENDAS_SIN_CASAR_CONTEO');
  });
});
