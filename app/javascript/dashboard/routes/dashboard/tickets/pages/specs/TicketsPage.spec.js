import { shallowMount } from '@vue/test-utils';
import { nextTick, ref } from 'vue';
import TicketsPage from '../TicketsPage.vue';

const recordsRef = ref([]);
const metaRef = ref({ count: 0, perPage: 25, metricas: null });
const catalogosRef = ref({});
const dispatch = vi.fn().mockResolvedValue();
const push = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter => {
    if (getter === 'pqrInbox/getRecords') return recordsRef;
    if (getter === 'pqrInbox/getMeta') return metaRef;
    if (getter === 'tickets/getCatalogos') return catalogosRef;
    if (getter === 'agents/getAgents') return ref([]);
    return ref({ isFetching: false }); // pqrInbox/getUIFlags
  },
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
  useRouter: () => ({ push }),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const fila = garantia => ({
  id: 7,
  title: 'Garantía #3274 – RICARDO BORDA',
  numero_radicado: '#3274',
  cliente: { nombre: null, documento: '80089010' },
  etapa: { codigo: 'solucionado', nombre: 'Solucionado' },
  garantia,
});

const ultimoFetch = () =>
  dispatch.mock.calls.filter(([accion]) => accion === 'pqrInbox/fetch').at(-1);

const montar = () =>
  shallowMount(TicketsPage, { global: { directives: { tooltip: {} } } });

describe('TicketsPage.vue — orden y filtro por garantía (BAN-03)', () => {
  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
    push.mockClear();
    recordsRef.value = [];
    catalogosRef.value = {};
  });

  it('la columna de etapa dice "Etapa PQR" y todas las columnas son ordenables', () => {
    recordsRef.value = [fila(null)];
    const wrapper = montar();

    const columnas = wrapper.findAllComponents({ name: 'OrdenColumna' });
    expect(columnas.map(c => c.props('columna'))).toEqual([
      'cliente',
      'radicado',
      'motivo',
      'etapa',
      'garantia',
      'vencimiento',
      'responsable',
    ]);
    expect(columnas[3].props('label')).toBe('TICKETS.INBOX.COLUMNS.STAGE_PQR');
  });

  it('ordenar pide al servidor la pagina 1 con sort y direction; "por defecto" los quita', async () => {
    recordsRef.value = [fila(null)];
    const wrapper = montar();
    const vencimiento = wrapper
      .findAllComponents({ name: 'OrdenColumna' })
      .find(c => c.props('columna') === 'vencimiento');

    vencimiento.vm.$emit('ordenar', 'desc');
    await nextTick();
    expect(ultimoFetch()[1]).toEqual({
      page: 1,
      sort: 'vencimiento',
      direction: 'desc',
    });

    vencimiento.vm.$emit('ordenar', '');
    await nextTick();
    expect(ultimoFetch()[1]).toEqual({ page: 1 });
  });

  it('la pestaña "En proceso" de garantía filtra por garantia_estado', async () => {
    const wrapper = montar();
    const boton = wrapper
      .findAll('button')
      .find(b => b.text() === 'TICKETS.INBOX.WARRANTY_TABS.IN_PROGRESS');

    await boton.trigger('click');
    await nextTick();

    expect(ultimoFetch()[1]).toEqual({
      page: 1,
      garantia_estado: 'en_proceso',
    });
  });

  it('muestra el proceso de una garantía finalizada (antes la celda quedaba vacía)', () => {
    recordsRef.value = [
      fila({
        numero_radicado: '3274',
        proceso: 'Garantía finalizada',
        proceso_codigo: 'garantia_finalizada',
        estado: 'finalizada',
      }),
    ];
    const wrapper = montar();

    expect(wrapper.text()).toContain('Garantía finalizada');
    expect(wrapper.text()).toContain('TICKETS.INBOX.WARRANTY_STATE.FINISHED');
  });

  it('ofrece los procesos de garantía del catálogo como filtro', () => {
    catalogosRef.value = {
      procesos_garantia: [
        { id: 3, codigo: 'recoleccion', nombre: 'Recolección' },
      ],
    };
    const wrapper = montar();

    const selects = wrapper.findAllComponents({ name: 'Select' });
    const procesos = selects.find(s =>
      s.props('options').some(o => o.label === 'Recolección')
    );
    expect(procesos.props('options')[0].label).toBe(
      'TICKETS.INBOX.FILTERS.ALL_WARRANTY_PROCESSES'
    );
  });
});
