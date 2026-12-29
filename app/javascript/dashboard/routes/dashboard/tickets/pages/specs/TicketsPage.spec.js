import { enableAutoUnmount, shallowMount } from '@vue/test-utils';
import { nextTick, reactive, ref } from 'vue';
import PqrInboxAPI from 'dashboard/api/pqr';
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
    if (getter === 'getCurrentUserID') return ref(1);
    return ref({ isFetching: false }); // pqrInbox/getUIFlags
  },
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('dashboard/api/pqr', () => ({
  default: { filtros: vi.fn(() => Promise.resolve({ data: {} })) },
}));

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

describe('TicketsPage.vue — orden y columna de garantía (BAN-03)', () => {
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

    const columnas = wrapper.findAllComponents({ name: 'MenuColumna' });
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
      .findAllComponents({ name: 'MenuColumna' })
      .find(c => c.props('columna') === 'vencimiento');

    vencimiento.vm.$emit('ordenar', 'vencimiento', 'desc');
    await nextTick();
    expect(ultimoFetch()[1]).toEqual({
      page: 1,
      sort: 'vencimiento',
      direction: 'desc',
    });

    vencimiento.vm.$emit('ordenar', 'vencimiento', '');
    await nextTick();
    expect(ultimoFetch()[1]).toEqual({ page: 1 });
  });

  it('cada columna trae su filtro de la barra y cuenta los activos (BAN-10)', () => {
    route.query = { garantia_estado: 'en_proceso', mine: 'true' };
    recordsRef.value = [fila(null)];
    const wrapper = montar();

    const columnas = wrapper.findAllComponents({ name: 'MenuColumna' });
    expect(columnas.map(c => c.props('activos'))).toEqual([
      0, 0, 0, 0, 1, 0, 1,
    ]);
    expect(columnas.map(c => c.props('alinearFinal'))).toEqual([
      false,
      false,
      false,
      false,
      false,
      true,
      true,
    ]);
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

    const activa = wrapper.find('[role="tab"][aria-selected="true"]');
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

describe('TicketsPage.vue — barra de filtros y etiquetas activas (BAN-09)', () => {
  const fetches = () =>
    dispatch.mock.calls.filter(([accion]) => accion === 'pqrInbox/fetch');
  const barra = wrapper => wrapper.findComponent({ name: 'BarraFiltros' });
  const etiquetasActivas = wrapper =>
    wrapper.findComponent({ name: 'EtiquetasActivas' });
  const botonConTexto = (wrapper, texto) =>
    wrapper.findAll('button').find(b => b.text() === texto);

  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
    replace.mockClear();
    PqrInboxAPI.filtros.mockClear();
    route.query = {};
    recordsRef.value = [];
    catalogosRef.value = {
      procesos_garantia: [{ id: 3, nombre: 'Recolección' }],
    };
  });

  it('pide las opciones de cada filtro con los parametros de la vista, sin la pagina', async () => {
    route.query = { tipo_id: '5', page: '2' };
    montar();
    await nextTick();

    expect(PqrInboxAPI.filtros).toHaveBeenCalledWith(
      { tipo_id: '5' },
      { signal: expect.any(AbortSignal) }
    );
  });

  it('varios cambios de la barra recargan una sola vez desde la pagina 1', async () => {
    route.query = { page: '3' };
    const wrapper = montar();
    await nextTick();

    barra(wrapper).vm.$emit('cambiar', {
      garantia_estado: 'en_proceso',
      garantia_proceso_id: 3,
    });
    await nextTick();

    expect(fetches()).toHaveLength(2);
    expect(fetches()[1][1]).toEqual({
      page: 1,
      garantia_estado: 'en_proceso',
      garantia_proceso_id: 3,
    });
  });

  it('las pestañas van bajo «Estado de la PQR» y al lado «Garantía vinculada»', () => {
    const wrapper = montar();

    expect(wrapper.text()).toContain('TICKETS.INBOX.TABS.LABEL');
    expect(wrapper.text()).toContain('TICKETS.INBOX.LINKED_WARRANTY.LABEL');
  });

  it('«Garantía vinculada»: un estado de garantía cuenta como «Con garantía» y «Sin garantía» quita el proceso', async () => {
    route.query = { garantia_estado: 'en_proceso', garantia_proceso_id: '3' };
    const wrapper = montar();
    await nextTick();

    expect(
      botonConTexto(wrapper, 'TICKETS.INBOX.LINKED_WARRANTY.WITH').attributes(
        'aria-pressed'
      )
    ).toBe('true');

    await botonConTexto(
      wrapper,
      'TICKETS.INBOX.LINKED_WARRANTY.WITHOUT'
    ).trigger('click');

    expect(fetches().at(-1)[1]).toEqual({
      page: 1,
      garantia_estado: 'sin_garantia',
    });
  });

  it('las etiquetas activas salen solo con filtros y su ✕ quita el filtro', async () => {
    const wrapper = montar();
    expect(etiquetasActivas(wrapper).exists()).toBe(false);

    route.query = { mine: 'true', sin_responder: 'true' };
    await nextTick();
    expect(
      etiquetasActivas(wrapper)
        .props('etiquetas')
        .map(e => e.clave)
    ).toEqual(['sin_responder', 'assignee_id']);

    etiquetasActivas(wrapper).vm.$emit('quitar', 'assignee_id');
    await nextTick();

    expect(route.query).toEqual({ sin_responder: 'true' });
  });

  it('«Limpiar todo» deja la bandeja y la URL como al entrar sin parametros', async () => {
    route.query = { ciudad: 'Bogotá', canal: ['manual'], page: '2' };
    const wrapper = montar();
    await nextTick();

    etiquetasActivas(wrapper).vm.$emit('limpiarTodo');
    await nextTick();

    expect(replace).toHaveBeenLastCalledWith({ query: {} });
    expect(fetches().at(-1)[1]).toEqual({ page: 1 });
    expect(etiquetasActivas(wrapper).exists()).toBe(false);
  });
});

describe('TicketsPage.vue — tarjetas del encabezado clickeables (VIS-06)', () => {
  const fetches = () =>
    dispatch.mock.calls.filter(([accion]) => accion === 'pqrInbox/fetch');
  // Solo «Sin responder» y «Abren garantía» coinciden 1:1 con un filtro.
  const metricas = {
    radicadas: 3,
    radicadas_mes: 3,
    dentro_plazo: 3,
    sin_responder: 2,
    abren_garantia: 1,
    vencen_semana: 0,
  };
  const tarjeta = (wrapper, texto) =>
    wrapper.findAll('[aria-pressed]').find(el => el.text().includes(texto));

  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
    replace.mockClear();
    route.query = {};
    recordsRef.value = [];
    catalogosRef.value = {};
    metaRef.value = { count: 3, perPage: 25, metricas };
  });

  afterEach(() => {
    metaRef.value = { count: 0, perPage: 25, metricas: null };
  });

  it('«Sin responder» filtra las sin responder y sincroniza la pestaña', async () => {
    const wrapper = montar();
    await nextTick();
    const antes = fetches().length;

    const card = tarjeta(wrapper, 'TICKETS.INBOX.METRICS.UNANSWERED');
    expect(card).toBeTruthy();

    await card.trigger('click');
    await nextTick();

    expect(wrapper.find('[role="tab"][aria-selected="true"]').text()).toBe(
      'TICKETS.INBOX.TABS.UNANSWERED'
    );
    expect(fetches().length).toBeGreaterThan(antes);
  });

  // Revisión de Jhan (VIS-06): la tarjeta cuenta respetando los filtros activos (la
  // etapa incluida), así que el clic debe conservarlos y solo togglear sin_responder;
  // si borrara la etapa, mostraría un conjunto distinto al que la tarjeta resumió.
  it('«Sin responder» con una etapa filtrada conserva la etapa y suma sin_responder', async () => {
    catalogosRef.value = {
      etapas_pqr: [{ id: 4, codigo: 'en_gestion', nombre: 'En gestión' }],
    };
    route.query = { etapa_id: '4' };
    const wrapper = montar();
    await nextTick();

    await tarjeta(wrapper, 'TICKETS.INBOX.METRICS.UNANSWERED').trigger('click');
    await nextTick();

    expect(fetches().at(-1)[1]).toEqual({
      page: 1,
      etapa_id: '4',
      sin_responder: true,
    });
  });

  it('un segundo clic en «Sin responder» quita solo sin_responder y deja la etapa', async () => {
    catalogosRef.value = {
      etapas_pqr: [{ id: 4, codigo: 'en_gestion', nombre: 'En gestión' }],
    };
    route.query = { etapa_id: '4', sin_responder: 'true' };
    const wrapper = montar();
    await nextTick();

    await tarjeta(wrapper, 'TICKETS.INBOX.METRICS.UNANSWERED').trigger('click');
    await nextTick();

    expect(fetches().at(-1)[1]).toEqual({ page: 1, etapa_id: '4' });
  });

  it('«Abren garantía» filtra las que tienen garantía vinculada', async () => {
    const wrapper = montar();
    await nextTick();

    const card = tarjeta(wrapper, 'TICKETS.INBOX.METRICS.WARRANTY');
    expect(card).toBeTruthy();

    await card.trigger('click');
    await nextTick();

    expect(fetches().at(-1)[1]).toEqual({
      page: 1,
      garantia_estado: 'con_garantia',
    });
  });

  it('volver a hacer clic en la tarjeta activa quita el filtro (toggle)', async () => {
    route.query = { garantia_estado: 'con_garantia' };
    const wrapper = montar();
    await nextTick();

    const card = tarjeta(wrapper, 'TICKETS.INBOX.METRICS.WARRANTY');
    expect(card.attributes('aria-pressed')).toBe('true');

    await card.trigger('click');
    await nextTick();

    expect(fetches().at(-1)[1]).toEqual({ page: 1 });
  });

  it('las tarjetas que divergen del filtro no son clickeables', async () => {
    const wrapper = montar();
    await nextTick();

    ['FILED', 'ON_TIME', 'DUE_WEEK'].forEach(clave => {
      expect(tarjeta(wrapper, `TICKETS.INBOX.METRICS.${clave}`)).toBeFalsy();
    });
  });
});
