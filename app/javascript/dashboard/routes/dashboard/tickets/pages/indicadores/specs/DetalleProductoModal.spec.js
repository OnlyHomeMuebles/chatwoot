import { defineComponent, h } from 'vue';
import { mount, flushPromises, RouterLinkStub } from '@vue/test-utils';
import DetalleProductoModal from '../DetalleProductoModal.vue';

// IND-24: "Detalle: {producto}" -- una fila por producto en garantía y "Ver
// caso" al expediente, también en casos migrados (sin conversación).
const { garantiasProducto } = vi.hoisted(() => ({
  garantiasProducto: vi.fn(),
}));

vi.mock('dashboard/api/helic3/indicadores', () => ({
  default: { garantiasProducto },
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '7' } }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

const DialogStub = defineComponent({
  props: { title: { type: String, default: '' } },
  setup(props, { expose, slots }) {
    expose({ open: vi.fn() });
    return () => h('div', [h('h3', props.title), slots.default?.()]);
  },
});

const montar = () =>
  mount(DetalleProductoModal, {
    props: { filtros: { anio: 2026, estado: 'en_gestion' } },
    global: { stubs: { Dialog: DialogStub, RouterLink: RouterLinkStub } },
  });

describe('DetalleProductoModal.vue (IND-24)', () => {
  beforeEach(() => {
    garantiasProducto.mockReset().mockResolvedValue({
      data: {
        detalle: [
          {
            id: 1,
            fecha: '2026-05-02',
            motivo: 'Calidad',
            detalle: 'Tela motosa',
            etapa: 'en_gestion',
            numero_radicado: 'G-15',
            ticket_id: 40,
          },
          {
            id: 2,
            fecha: '2026-03-01',
            motivo: null,
            detalle: null,
            etapa: 'solucionada',
            numero_radicado: 'G-9',
            ticket_id: 41,
          },
        ],
      },
    });
  });

  it('pide el detalle con los filtros de la pestaña y el producto', async () => {
    const wrapper = montar();

    await wrapper.vm.abrir('Cama Sion');

    expect(garantiasProducto).toHaveBeenCalledWith({
      anio: 2026,
      estado: 'en_gestion',
      producto: 'Cama Sion',
    });
  });

  it('muestra una fila por producto con fecha, motivo, detalle y etapa', async () => {
    const wrapper = montar();

    await wrapper.vm.abrir('Cama Sion');
    await flushPromises();

    const filas = wrapper.findAll('tbody tr');
    expect(filas).toHaveLength(2);
    expect(filas[0].text()).toContain('02/05/2026');
    expect(filas[0].text()).toContain('Tela motosa');
    expect(filas[0].text()).toContain(
      'HELIC3_INDICADORES.GARANTIAS.CASES.STAGE_EN_GESTION'
    );
    expect(filas[1].text()).toContain('HELIC3_INDICADORES.GARANTIAS.NO_MOTIVE');
  });

  it('"Ver caso" abre el expediente, no la conversación', async () => {
    const wrapper = montar();

    await wrapper.vm.abrir('Cama Sion');
    await flushPromises();

    const enlaces = wrapper.findAllComponents(RouterLinkStub);
    expect(enlaces[1].props('to')).toEqual({
      name: 'helic3_pqr_detail',
      params: { accountId: '7', id: 41 },
    });
    expect(enlaces[1].text()).toContain('#G-9');
  });
});
