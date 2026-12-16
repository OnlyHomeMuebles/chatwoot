import { shallowMount } from '@vue/test-utils';
import { nextTick, ref } from 'vue';
import GarantiaFormDialog from '../../GarantiaFormDialog.vue';

const catalogosRef = ref({
  coberturas_ciudad: [
    {
      id: 1,
      nombre: 'Armenia',
      municipio_id: 501,
      tecnico_propio: true,
      proceso_inicial_nombre: 'Visita técnica',
    },
  ],
  motivos_garantia: [{ id: 7, nombre: 'Defecto de fabricación' }],
  detalles_tipificados: [
    { id: 3, nombre: 'Producto mal pintado' },
    { id: 4, nombre: 'Rayón en superficie' },
  ],
  resultados: [{ id: 10, nombre: 'Aplica garantía', abre_garantia: true }],
});
const uiFlagsRef = ref({ isUpdating: false });
const dispatch = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter =>
    getter === 'tickets/getUIFlags' ? uiFlagsRef : catalogosRef,
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: k => k }) }));

// Dialog stub con open/close para que `dialogRef.value.open()` no falle en shallowMount.
const DialogStub = {
  name: 'Dialog',
  props: ['disableConfirmButton'],
  emits: ['confirm'],
  template: '<div><slot /></div>',
  methods: { open() {}, close() {} },
};

const montar = () =>
  shallowMount(GarantiaFormDialog, {
    global: { stubs: { Dialog: DialogStub } },
  });

beforeEach(() => dispatch.mockReset());

describe('GarantiaFormDialog (ERP-15)', () => {
  it('abre con una fila por producto de la ficha (prefill.productos)', () => {
    const vm = montar().vm;

    vm.open({ id: 1 }, 10, {
      productos: [
        { nombre: 'Puerta Milano', referencia: 'MIL-200', fuente: 'erp' },
        { nombre: 'Cerradura Premium', referencia: 'CER-050', fuente: 'erp' },
      ],
      municipio_id: 501,
    });

    expect(vm.productos).toHaveLength(2);
    expect(vm.productos.map(p => p.producto_nombre)).toEqual([
      'Puerta Milano',
      'Cerradura Premium',
    ]);
    expect(vm.productos.map(p => p.producto_referencia)).toEqual([
      'MIL-200',
      'CER-050',
    ]);
  });

  it('sin lista de productos, cae al producto unico (compat chat / MAN-03)', () => {
    const vm = montar().vm;

    vm.open({ id: 1 }, 10, {
      producto_nombre: 'Mesa',
      producto_referencia: 'M-1',
    });

    expect(vm.productos).toHaveLength(1);
    expect(vm.productos[0].producto_nombre).toBe('Mesa');
  });
});

describe('GarantiaFormDialog (GAR-07: detalle por producto)', () => {
  it('pide el detalle tipificado por producto (hay selector, no read-only)', async () => {
    const wrapper = montar();

    wrapper.vm.open({ id: 1 }, 10, { producto_nombre: 'Mesa' });
    await nextTick();

    expect(wrapper.find('[data-testid="select-detalle"]').exists()).toBe(true);
    expect(wrapper.find('[data-testid="detalle-reportado"]').exists()).toBe(
      false
    );
  });

  it('ofrece todos los detalles del catálogo (autónomo, no filtra por motivo)', () => {
    const vm = montar().vm;
    vm.open({ id: 1 }, 10, { producto_nombre: 'Mesa' });

    expect(vm.detalleOptions).toEqual([
      { value: 3, label: 'Producto mal pintado' },
      { value: 4, label: 'Rayón en superficie' },
    ]);
  });

  it('el payload envia detalle_tipificado_id por producto', async () => {
    const wrapper = montar();
    wrapper.vm.open({ id: 5 }, 10, {
      producto_nombre: 'Mesa',
      municipio_id: 501,
    });
    wrapper.vm.productos[0].motivo_garantia_id = 7;
    wrapper.vm.productos[0].detalle_tipificado_id = 3;
    await nextTick();

    wrapper.findComponent(DialogStub).vm.$emit('confirm');
    await nextTick();

    expect(dispatch).toHaveBeenCalledWith('tickets/resolver', {
      id: 5,
      resultadoId: 10,
      garantia: {
        cobertura_ciudad_id: 1,
        items: [
          {
            producto_nombre: 'Mesa',
            producto_referencia: '',
            motivo_garantia_id: 7,
            detalle_tipificado_id: 3,
          },
        ],
      },
    });
  });

  it('confirmar queda deshabilitado sin motivo y dice que falta', async () => {
    const wrapper = montar();
    wrapper.vm.open({ id: 1 }, 10, {
      producto_nombre: 'Mesa',
      municipio_id: 501,
      detalle_nombre: 'Producto mal pintado',
    });
    await nextTick();

    expect(wrapper.vm.puedeConfirmar).toBe(false);
    expect(wrapper.vm.faltante).toBe('TICKETS.WARRANTY.FORM.MISSING_MOTIVE');
    expect(
      wrapper.findComponent(DialogStub).props('disableConfirmButton')
    ).toBe(true);

    wrapper.findComponent(DialogStub).vm.$emit('confirm');
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('los productos precargados se muestran en solo lectura', async () => {
    const wrapper = montar();
    wrapper.vm.open({ id: 1 }, 10, {
      productos: [{ nombre: 'Puerta Milano', referencia: 'MIL-200' }],
    });
    await nextTick();

    expect(wrapper.find('[data-testid="producto-nombre"]').text()).toContain(
      'Puerta Milano'
    );
    expect(wrapper.find('[data-testid="input-nombre"]').exists()).toBe(false);
  });

  it('desde el chat sin productos abre una tarjeta editable vacia', async () => {
    const wrapper = montar();
    wrapper.vm.open({ id: 1 }, 10, { detalle_nombre: 'Producto mal pintado' });
    await nextTick();

    expect(wrapper.vm.productos).toHaveLength(1);
    expect(wrapper.find('[data-testid="input-nombre"]').exists()).toBe(true);
    expect(wrapper.vm.faltante).toBe('TICKETS.WARRANTY.FORM.MISSING_CITY');
  });

  it('sin detalle en el producto no deja confirmar y dice que falta', async () => {
    const wrapper = montar();
    wrapper.vm.open({ id: 1 }, 10, {
      producto_nombre: 'Mesa',
      municipio_id: 501,
    });
    wrapper.vm.productos[0].motivo_garantia_id = 7;
    await nextTick();

    expect(wrapper.vm.puedeConfirmar).toBe(false);
    expect(wrapper.find('[data-testid="faltante"]').text()).toBe(
      'TICKETS.WARRANTY.FORM.MISSING_DETAIL'
    );
    expect(
      wrapper.findComponent(DialogStub).props('disableConfirmButton')
    ).toBe(true);

    wrapper.findComponent(DialogStub).vm.$emit('confirm');
    expect(dispatch).not.toHaveBeenCalled();
  });

  it('con ciudad, motivo y detalle deja confirmar', async () => {
    const wrapper = montar();
    wrapper.vm.open({ id: 1 }, 10, {
      producto_nombre: 'Mesa',
      municipio_id: 501,
    });
    wrapper.vm.productos[0].motivo_garantia_id = 7;
    wrapper.vm.productos[0].detalle_tipificado_id = 3;
    await nextTick();

    expect(wrapper.vm.faltante).toBe('');
    expect(wrapper.vm.puedeConfirmar).toBe(true);
  });

  // CIU-05 (CA1): la ficha ya trae el id del municipio del catalogo DANE, asi que
  // el precargado cruza id contra id (cobertura.municipio_id), no por nombre.
  it('precarga la cobertura por municipio_id, no por nombre (CIU-05)', () => {
    const vm = montar().vm;

    vm.open({ id: 1 }, 10, { municipio_id: 501, producto_nombre: 'Mesa' });

    expect(vm.ciudadId).toBe(1);
  });

  it('sin cobertura para ese municipio, la ciudad queda vacia (CIU-05)', () => {
    const vm = montar().vm;

    vm.open({ id: 1 }, 10, { municipio_id: 99999, producto_nombre: 'Mesa' });

    expect(vm.ciudadId).toBe('');
  });
});
