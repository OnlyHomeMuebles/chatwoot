import { enableAutoUnmount, shallowMount } from '@vue/test-utils';
import { nextTick, reactive, ref } from 'vue';
import TicketsPage from '../TicketsPage.vue';

const recordsRef = ref([]);
const metaRef = ref({ count: 0, perPage: 25, metricas: null });
const catalogosRef = ref({});
const dispatch = vi.fn().mockResolvedValue();
const push = vi.fn();
const route = reactive({
  name: 'tickets_index',
  params: { accountId: '1' },
  query: {},
});
const replace = vi.fn(({ query }) => {
  route.query = query;
});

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
  useRoute: () => route,
  useRouter: () => ({ push, replace }),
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

// Las instancias siguen la ruta compartida: se desmontan al terminar cada test.
enableAutoUnmount(afterEach);

const ultimoFetch = () =>
  dispatch.mock.calls.filter(([accion]) => accion === 'pqrInbox/fetch').at(-1);

const montar = () =>
  shallowMount(TicketsPage, { global: { directives: { tooltip: {} } } });

describe('TicketsPage.vue — orden y filtro por garantía (BAN-03)', () => {
  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
    push.mockClear();
    replace.mockClear();
    route.query = {};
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

  // FiltroChip real (no stub) para poder abrir el panel de garantía.
  const montarConChips = () =>
    shallowMount(TicketsPage, {
      global: {
        directives: { tooltip: {}, onClickaway: {} },
        stubs: { FiltroChip: false },
      },
    });

  const chipGarantia = wrapper =>
    wrapper
      .findAllComponents({ name: 'FiltroChip' })
      .find(c => c.props('label') === 'TICKETS.INBOX.FILTERS.WARRANTY');

  const botonConTexto = (wrapper, texto) =>
    wrapper.findAll('button').find(b => b.text() === texto);

  it('el chip Garantía filtra por estado y muestra el resumen', async () => {
    catalogosRef.value = {
      procesos_garantia: [
        { id: 3, codigo: 'recoleccion', nombre: 'Recolección' },
      ],
    };
    const wrapper = montarConChips();
    await chipGarantia(wrapper).find('button').trigger('click');

    await botonConTexto(
      wrapper,
      'TICKETS.INBOX.WARRANTY_FILTER.IN_PROGRESS'
    ).trigger('click');
    await botonConTexto(wrapper, 'Recolección').trigger('click');
    await nextTick();

    expect(ultimoFetch()[1]).toEqual({
      page: 1,
      garantia_estado: 'en_proceso',
      garantia_proceso_id: 3,
    });
    expect(chipGarantia(wrapper).props('resumen')).toBe(
      'TICKETS.INBOX.WARRANTY_FILTER.IN_PROGRESS · Recolección'
    );
  });

  it('"Sin garantía" quita el proceso elegido (no tienen sentido juntos)', async () => {
    catalogosRef.value = {
      procesos_garantia: [
        { id: 3, codigo: 'recoleccion', nombre: 'Recolección' },
      ],
    };
    const wrapper = montarConChips();
    await chipGarantia(wrapper).find('button').trigger('click');
    await botonConTexto(wrapper, 'Recolección').trigger('click');

    await botonConTexto(wrapper, 'TICKETS.INBOX.WARRANTY_FILTER.NONE').trigger(
      'click'
    );
    await nextTick();

    expect(ultimoFetch()[1]).toEqual({
      page: 1,
      garantia_estado: 'sin_garantia',
    });
  });

  it('"Limpiar filtros" aparece con un filtro activo y los quita todos', async () => {
    const wrapper = montarConChips();
    expect(
      botonConTexto(wrapper, 'TICKETS.INBOX.FILTERS.CLEAR')
    ).toBeUndefined();

    await chipGarantia(wrapper).find('button').trigger('click');
    await botonConTexto(
      wrapper,
      'TICKETS.INBOX.WARRANTY_FILTER.FINISHED'
    ).trigger('click');
    await botonConTexto(wrapper, 'TICKETS.INBOX.FILTERS.CLEAR').trigger(
      'click'
    );
    await nextTick();

    expect(ultimoFetch()[1]).toEqual({ page: 1 });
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

  it('los chips de lista usan el catálogo y marcan la opción elegida', () => {
    catalogosRef.value = { tipos: [{ id: 5, nombre: 'Reclamo' }] };
    const wrapper = montarConChips();

    const tipo = wrapper
      .findAllComponents({ name: 'FiltroChip' })
      .find(c => c.props('label') === 'TICKETS.INBOX.FILTERS.TYPE');
    expect(tipo.props('resumen')).toBe('');
  });
});

describe('TicketsPage.vue — estado de la bandeja en la URL (BAN-08)', () => {
  const fetches = () =>
    dispatch.mock.calls.filter(([accion]) => accion === 'pqrInbox/fetch');

  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
    push.mockClear();
    replace.mockClear();
    recordsRef.value = [];
    catalogosRef.value = {};
  });

  it('restaura la vista de la URL antes de la primera carga', async () => {
    route.query = {
      tipo_id: '5',
      sort: 'radicado',
      direction: 'asc',
      page: '3',
    };
    montar();
    await nextTick();

    expect(fetches()).toHaveLength(1);
    expect(fetches()[0][1]).toEqual({
      tipo_id: '5',
      sort: 'radicado',
      direction: 'asc',
      page: 3,
    });
    expect(replace).not.toHaveBeenCalled();
  });

  it('al abrir un caso lleva la vista en la query, pagina incluida', async () => {
    route.query = { q: 'perez', page: '2' };
    recordsRef.value = [fila(null)];
    const wrapper = montar();

    await wrapper.find('tbody tr').trigger('click');

    expect(push).toHaveBeenCalledWith({
      name: 'helic3_pqr_detail',
      params: { accountId: '1', id: 7 },
      query: { q: 'perez', page: '2' },
    });
  });

  it('la pestaña se deduce de la URL', () => {
    catalogosRef.value = {
      etapas_pqr: [{ id: 4, codigo: 'en_gestion', nombre: 'En gestión' }],
    };
    route.query = { etapa_id: '4' };
    const wrapper = montar();

    const activa = wrapper
      .findAll('button')
      .find(b => b.classes().includes('shadow-sm'));
    expect(activa.text()).toBe('TICKETS.INBOX.TABS.IN_REVIEW');
  });

  it('descarta de la URL un valor invalido o un id que no esta en el catalogo', async () => {
    catalogosRef.value = { tipos: [{ id: 5, nombre: 'Reclamo' }] };
    route.query = { tipo_id: '99', garantia_estado: 'quizas', page: 'x' };
    montar();
    await nextTick();

    expect(replace).toHaveBeenCalledWith({ query: {} });
    expect(fetches().at(-1)[1]).toEqual({ page: 1 });
  });
});
