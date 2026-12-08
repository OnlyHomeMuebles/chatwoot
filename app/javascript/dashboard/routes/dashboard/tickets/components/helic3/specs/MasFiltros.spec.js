import { flushPromises, mount } from '@vue/test-utils';
import { defineComponent, h, nextTick, reactive, ref } from 'vue';
import PqrInboxAPI from 'dashboard/api/pqr';
import MasFiltros from '../MasFiltros.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

vi.mock('dashboard/api/pqr', () => ({ default: { filtros: vi.fn() } }));

// El panel lateral real se teletransporta al body; aqui basta con abrir y
// cerrar (la ✕, Esc y el clic afuera los resuelve SidePanel).
const SidePanel = defineComponent({
  name: 'SidePanel',
  props: { description: { type: String, default: '' } },
  setup(props, { expose, slots }) {
    const abierto = ref(false);
    const close = () => {
      abierto.value = false;
    };
    expose({
      open: () => {
        abierto.value = true;
      },
      close,
    });
    return () =>
      abierto.value
        ? h('div', { class: 'panel' }, [
            h('button', { class: 'cerrar', onClick: close }, '✕'),
            h('p', { class: 'descripcion' }, props.description),
            slots.default(),
            slots.footer(),
          ])
        : null;
  },
});

const op = value => ({ value, label: value, count: null });
const LISTAS = {
  detalle_tipificado_id: [{ value: 12, label: 'Referencia', count: 1 }],
  canal: ['whatsapp', 'instagram', 'messenger', 'manual'].map(op),
  creado_por: ['agente', 'asesor', 'migrado'].map(op),
  amparo: ['dentro', 'fuera', 'sin_fecha'].map(op),
  centro_operacion: [op('Bodega Norte')],
};

const filtrosVacios = () =>
  reactive({
    sin_responder: true,
    detalle_tipificado_id: '',
    canal: [],
    creado_por: [],
    compra_desde: '',
    compra_hasta: '',
    amparo: '',
    centro_operacion: '',
    factura: '',
    producto: '',
  });

const montar = ({ filtros = filtrosVacios(), resumen = () => '' } = {}) =>
  mount(MasFiltros, {
    props: {
      filtros,
      listas: LISTAS,
      parametros: () => ({ sin_responder: true, canal: filtros.canal }),
      resumen,
    },
    global: { stubs: { SidePanel } },
  });

const boton = (wrapper, texto) =>
  wrapper.findAll('button').find(b => b.text() === texto);
const abrir = async wrapper => {
  await wrapper.find('button').trigger('click');
  await nextTick();
};
const ultimoConteo = () => PqrInboxAPI.filtros.mock.calls.at(-1)[0];
const aplicar = wrapper =>
  wrapper.findAll('.panel button').at(-1).trigger('click');

describe('MasFiltros.vue — panel «Más filtros» (BAN-11)', () => {
  beforeEach(() => {
    PqrInboxAPI.filtros.mockReset();
    PqrInboxAPI.filtros.mockResolvedValue({ data: { total: 4 } });
  });

  it('el botón cuenta los filtros del panel que están aplicados', () => {
    const activos = ['canal', 'amparo'];
    const wrapper = montar({
      resumen: clave => (activos.includes(clave) ? 'x' : ''),
    });

    expect(wrapper.find('button').text()).toBe(
      'TICKETS.INBOX.MORE_FILTERS.BUTTON_COUNT {"n":2}'
    );
  });

  it('al abrir copia lo aplicado y muestra el total de la vista con el panel', async () => {
    const filtros = filtrosVacios();
    filtros.canal = ['manual'];
    const wrapper = montar({ filtros });

    await abrir(wrapper);
    await flushPromises();

    expect(boton(wrapper, 'manual').attributes('aria-pressed')).toBe('true');
    expect(ultimoConteo()).toEqual({ sin_responder: true, canal: ['manual'] });
    expect(wrapper.text()).toContain(
      'TICKETS.INBOX.MORE_FILTERS.APPLY_COUNT {"n":4}'
    );
    expect(wrapper.find('.descripcion').text()).toBe(
      'TICKETS.INBOX.MORE_FILTERS.ACTIVE {"n":1}'
    );
  });

  it('nada se aplica hasta «Ver N casos»; Canal acepta varios y Amparo uno', async () => {
    const wrapper = montar();
    await abrir(wrapper);

    await boton(wrapper, 'whatsapp').trigger('click');
    await boton(wrapper, 'manual').trigger('click');
    await boton(wrapper, 'dentro').trigger('click');
    await boton(wrapper, 'fuera').trigger('click');
    await nextTick();

    expect(wrapper.emitted('aplicar')).toBeUndefined();
    expect(ultimoConteo()).toEqual({
      sin_responder: true,
      canal: ['whatsapp', 'manual'],
      amparo: 'fuera',
    });

    await aplicar(wrapper);

    expect(wrapper.emitted('aplicar')).toEqual([
      [
        {
          detalle_tipificado_id: '',
          canal: ['whatsapp', 'manual'],
          creado_por: [],
          compra_desde: '',
          compra_hasta: '',
          amparo: 'fuera',
          centro_operacion: '',
          factura: '',
          producto: '',
        },
      ],
    ]);
    expect(wrapper.find('.panel').exists()).toBe(false);
  });

  it('cerrar sin aplicar descarta el borrador', async () => {
    const wrapper = montar();
    await abrir(wrapper);
    await boton(wrapper, 'instagram').trigger('click');

    await wrapper.find('.cerrar').trigger('click');
    await abrir(wrapper);

    expect(boton(wrapper, 'instagram').attributes('aria-pressed')).toBe(
      'false'
    );
    expect(wrapper.emitted('aplicar')).toBeUndefined();
  });

  it('«Limpiar» vacía solo los campos del panel', async () => {
    const filtros = filtrosVacios();
    Object.assign(filtros, { canal: ['manual'], factura: 'FV-1' });
    const wrapper = montar({ filtros });
    await abrir(wrapper);

    await boton(wrapper, 'TICKETS.INBOX.MORE_FILTERS.CLEAR').trigger('click');
    await nextTick();

    expect(ultimoConteo()).toEqual({ sin_responder: true });
    await aplicar(wrapper);
    expect(wrapper.emitted('aplicar')[0][0]).toMatchObject({
      canal: [],
      factura: '',
    });
  });

  it('Factura espera 300 ms antes de volver a contar', async () => {
    vi.useFakeTimers();
    const wrapper = montar();
    await abrir(wrapper);
    PqrInboxAPI.filtros.mockClear();

    await wrapper
      .find(
        'input[placeholder="TICKETS.INBOX.MORE_FILTERS.INVOICE_PLACEHOLDER"]'
      )
      .setValue('FV');
    vi.advanceTimersByTime(299);
    expect(PqrInboxAPI.filtros).not.toHaveBeenCalled();

    vi.advanceTimersByTime(1);
    expect(ultimoConteo()).toEqual({ sin_responder: true, factura: 'FV' });
    vi.useRealTimers();
  });
});
