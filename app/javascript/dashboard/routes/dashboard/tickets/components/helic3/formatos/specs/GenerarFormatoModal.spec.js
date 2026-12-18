import { shallowMount, flushPromises } from '@vue/test-utils';
import GenerarFormatoModal from '../GenerarFormatoModal.vue';
import ProductosDelFormato from '../ProductosDelFormato.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import GenerarFormatoAPI from 'dashboard/api/helic3/generarFormato';

const dispatch = vi.fn().mockResolvedValue();
const alert = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: (...args) => alert(...args),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

// el cliente API se mockea: probamos la logica del modal (seleccion, faltantes,
// generar), no las llamadas HTTP reales.
vi.mock('dashboard/api/helic3/generarFormato', () => ({
  default: {
    listar: vi.fn(),
    vistaPrevia: vi.fn(),
    generar: vi.fn(),
  },
}));

const MARCADORES_EDITABLES = {
  PRODUCTO: { etiqueta: 'Nombre del producto', tipo: 'texto' },
  PRODUCTO_DESCRIPCION: { etiqueta: 'Descripción', tipo: 'area' },
  PRODUCTO_NUEVO: { etiqueta: 'Producto nuevo', tipo: 'texto' },
};

const respuestaListar = {
  data: {
    marcadores_editables: MARCADORES_EDITABLES,
    formatos: [
      {
        id: 1,
        codigo: 'visita_tecnica',
        nombre: 'No. 3 · Visita de técnico',
        plantilla_activa: {
          id: 10,
          version: 1,
          marcadores: ['CLIENTE', 'CEDULA'],
        },
      },
      {
        id: 2,
        codigo: 'recoleccion_productos',
        nombre: 'No. 5 · Recolección',
        plantilla_activa: null,
      },
      {
        id: 3,
        codigo: 'cambio_producto',
        nombre: 'No. 4 · Cambio de producto',
        plantilla_activa: {
          id: 11,
          version: 1,
          marcadores: ['PRODUCTO', 'PRODUCTO_NUEVO'],
        },
      },
    ],
    items: [
      {
        id: 9,
        producto_nombre: 'Sofá',
        proceso_codigo: 'visita_tecnica',
        formato_sugerido_id: 1,
        marcadores_vacios: ['CEDULA'],
        ultimos_productos: {},
      },
    ],
  },
};

const montarYAbrir = async (data = respuestaListar.data) => {
  GenerarFormatoAPI.listar.mockResolvedValue({ data });
  const wrapper = shallowMount(GenerarFormatoModal, {
    props: { ticketId: 7 },
    // el contenido del formulario vive en el slot del Dialog (stub); sin esto
    // shallowMount no lo renderiza y no habria data-testid que consultar.
    global: { renderStubDefaultSlot: true },
  });
  await wrapper.vm.open();
  await flushPromises();
  return wrapper;
};

beforeEach(() => {
  dispatch.mockClear();
  alert.mockClear();
  GenerarFormatoAPI.generar.mockClear();
  GenerarFormatoAPI.generar.mockResolvedValue({ data: { id: 99 } });
});

describe('GenerarFormatoModal.vue (FMT-04)', () => {
  it('al abrir carga los formatos y preselecciona el sugerido', async () => {
    const wrapper = await montarYAbrir();

    expect(GenerarFormatoAPI.listar).toHaveBeenCalledWith(7);
    // el formato sugerido (id 1, con plantilla) queda marcado
    expect(wrapper.find('[data-testid="badge-sugerido"]').exists()).toBe(true);
  });

  it('deshabilita el formato sin plantilla activa', async () => {
    const wrapper = await montarYAbrir();

    const sinPlantilla = wrapper.find('[data-testid="formato-2"]');
    expect(sinPlantilla.attributes('disabled')).toBeDefined();
  });

  it('calcula faltantes como la intersección de marcadores usados y vacíos', async () => {
    const wrapper = await montarYAbrir();

    // plantilla usa CLIENTE+CEDULA; el ítem tiene CEDULA vacío -> falta CEDULA
    const faltantes = wrapper.find('[data-testid="faltantes"]');
    expect(faltantes.exists()).toBe(true);
    expect(faltantes.text()).toContain('CEDULA');
    expect(faltantes.text()).not.toContain('CLIENTE');
  });

  it('al confirmar genera (sin filas si el formato no usa marcadores) y refresca', async () => {
    const wrapper = await montarYAbrir();

    await wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();

    expect(GenerarFormatoAPI.generar).toHaveBeenCalledWith(7, {
      formatoId: 1,
      itemId: 9,
      productos: [],
    });
    expect(dispatch).toHaveBeenCalledWith('pqrInbox/fetchDocumentos', 7);
  });

  it('pasa al componente de elementos los campos que usa la plantilla [FMT-08]', async () => {
    const wrapper = await montarYAbrir();
    await wrapper.find('[data-testid="formato-3"]').trigger('click');
    await flushPromises();

    const claves = wrapper
      .findComponent(ProductosDelFormato)
      .props('campos')
      .map(campo => campo.clave);
    // la plantilla de cambio usa PRODUCTO + PRODUCTO_NUEVO, no la descripción
    expect(claves).toEqual(['PRODUCTO', 'PRODUCTO_NUEVO']);
  });

  it('prellena la primera fila con el nombre del ítem [FMT-08]', async () => {
    const wrapper = await montarYAbrir();
    await wrapper.find('[data-testid="formato-3"]').trigger('click');
    await flushPromises();

    const filas = wrapper
      .findComponent(ProductosDelFormato)
      .props('modelValue');
    expect(filas).toEqual([{ PRODUCTO: 'Sofá', PRODUCTO_NUEVO: '' }]);
  });

  it('prellena las filas con la última generación [FMT-08]', async () => {
    const wrapper = await montarYAbrir({
      ...respuestaListar.data,
      items: [
        {
          ...respuestaListar.data.items[0],
          ultimos_productos: {
            cambio_producto: [
              { PRODUCTO: 'Mesa', PRODUCTO_NUEVO: 'Mesa XL' },
              { PRODUCTO: 'Silla', PRODUCTO_NUEVO: 'Silla XL' },
            ],
          },
        },
      ],
    });
    await wrapper.find('[data-testid="formato-3"]').trigger('click');
    await flushPromises();

    const filas = wrapper
      .findComponent(ProductosDelFormato)
      .props('modelValue');
    expect(filas).toEqual([
      { PRODUCTO: 'Mesa', PRODUCTO_NUEVO: 'Mesa XL' },
      { PRODUCTO: 'Silla', PRODUCTO_NUEVO: 'Silla XL' },
    ]);
  });

  it('deshabilita generar mientras una fila tenga una casilla vacía [FMT-08]', async () => {
    const wrapper = await montarYAbrir();
    await wrapper.find('[data-testid="formato-3"]').trigger('click');
    await flushPromises();

    // PRODUCTO prellenado pero PRODUCTO_NUEVO vacío -> no se puede generar
    expect(wrapper.findComponent(Dialog).props('disableConfirmButton')).toBe(
      true
    );

    await wrapper
      .findComponent(ProductosDelFormato)
      .vm.$emit('update:modelValue', [
        { PRODUCTO: 'Sofá', PRODUCTO_NUEVO: 'Sofá Turín' },
      ]);
    await flushPromises();
    expect(wrapper.findComponent(Dialog).props('disableConfirmButton')).toBe(
      false
    );
  });

  it('deja previsualizar aunque falte una casilla obligatoria [FMT-08]', async () => {
    const wrapper = await montarYAbrir();
    await wrapper.find('[data-testid="formato-3"]').trigger('click');
    await flushPromises();

    // PRODUCTO_NUEVO vacío: generar bloqueado, pero la vista previa SÍ disponible
    expect(wrapper.findComponent(Dialog).props('disableConfirmButton')).toBe(
      true
    );
    const btnPrevia = wrapper.find('[data-testid="btn-previa"]');
    expect(btnPrevia.exists()).toBe(true);
    // type="button": si fuera submit, enviaría el form del Dialog y generaría en vez de previsualizar
    expect(btnPrevia.attributes('type')).toBe('button');
  });

  it('envía las filas al generar [FMT-08]', async () => {
    const wrapper = await montarYAbrir();
    await wrapper.find('[data-testid="formato-3"]').trigger('click');
    await flushPromises();
    await wrapper
      .findComponent(ProductosDelFormato)
      .vm.$emit('update:modelValue', [
        { PRODUCTO: 'Sofá', PRODUCTO_NUEVO: 'Sofá Turín' },
      ]);
    await flushPromises();

    await wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();

    expect(GenerarFormatoAPI.generar).toHaveBeenCalledWith(7, {
      formatoId: 3,
      itemId: 9,
      productos: [{ PRODUCTO: 'Sofá', PRODUCTO_NUEVO: 'Sofá Turín' }],
    });
  });

  it('al fallar la generación muestra el mensaje del servidor [N3]', async () => {
    GenerarFormatoAPI.generar.mockRejectedValue({
      response: {
        status: 422,
        data: { error: 'el formato no tiene una plantilla activa' },
      },
    });
    const wrapper = await montarYAbrir();

    await wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();

    expect(alert).toHaveBeenCalledWith(
      'el formato no tiene una plantilla activa'
    );
  });
});

describe('GenerarFormatoModal.vue con varios productos (FMT-12)', () => {
  const dosProductos = {
    ...respuestaListar.data,
    items: [
      respuestaListar.data.items[0],
      {
        id: 12,
        producto_nombre: 'Comedor',
        proceso_codigo: 'cambio_producto',
        formato_sugerido_id: 3,
        marcadores_vacios: [],
        ultimos_productos: {},
      },
    ],
  };

  it('abre con el primer producto elegido y su formato sugerido', async () => {
    const wrapper = await montarYAbrir(dosProductos);

    expect(wrapper.find('[data-testid="select-item"]').element.value).toBe('9');
    expect(wrapper.find('[data-testid="formato-1"]').classes()).toContain(
      'border-n-blue-9'
    );
  });

  it('cambiar de producto cambia el sugerido y las filas del set', async () => {
    const wrapper = await montarYAbrir(dosProductos);

    await wrapper.find('[data-testid="select-item"]').setValue(12);
    await flushPromises();

    // el sugerido del Comedor es el de cambio (id 3), que pide filas
    expect(wrapper.find('[data-testid="formato-3"]').classes()).toContain(
      'border-n-blue-9'
    );
    expect(
      wrapper.findComponent(ProductosDelFormato).props('modelValue')
    ).toEqual([{ PRODUCTO: 'Comedor', PRODUCTO_NUEVO: '' }]);
  });

  it('al confirmar genera con el producto elegido', async () => {
    const wrapper = await montarYAbrir(dosProductos);

    await wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();

    expect(GenerarFormatoAPI.generar).toHaveBeenCalledWith(7, {
      formatoId: 1,
      itemId: 9,
      productos: [],
    });
  });
});
