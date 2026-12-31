import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import PqrDecisionesPage from '../PqrDecisionesPage.vue';
import Button from 'dashboard/components-next/button/Button.vue';

// Estado controlable de la cola de decisiones y del expediente que trae fetchOne.
const decisionesRef = ref([]);
const uiFlagsRef = ref({ isFetchingDecisiones: false });
const catalogosRef = ref({ resultados: [] });
const parametrosRef = ref([]);
const currentRoleRef = ref('administrator');
const expedienteRef = ref(null); // pqrInbox/getCurrent, tras fetchOne

const dispatch = vi.fn(() => Promise.resolve());

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter => {
    if (getter === 'pqrInbox/getDecisiones') return decisionesRef;
    if (getter === 'pqrInbox/getUIFlags') return uiFlagsRef;
    if (getter === 'tickets/getCatalogos') return catalogosRef;
    if (getter === 'pqrCatalogos/getParametros') return parametrosRef;
    if (getter === 'getCurrentRole') return currentRoleRef;
    return expedienteRef; // pqrInbox/getCurrent
  },
}));

vi.mock('vue-router', () => ({
  useRoute: () => ({ params: { accountId: '1' } }),
  useRouter: () => ({ push: vi.fn() }),
}));

const alert = vi.fn();
vi.mock('dashboard/composables', () => ({
  useAlert: (...args) => alert(...args),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

// Stub del modal de garantia con open() espiable: aprobar una propuesta que abre
// garantia debe abrir ESTE modal (ciudad+productos), no hacer el POST directo.
const garantiaOpen = vi.fn();
const GarantiaStub = {
  name: 'GarantiaFormDialog',
  template: '<div data-testid="garantia-dialog" />',
  methods: { open: garantiaOpen },
};

// Stub del dialogo de confirmacion (para resultados que NO abren garantia).
const dialogOpen = vi.fn();
const dialogClose = vi.fn();
const DialogStub = {
  name: 'Dialog',
  template: '<div />',
  methods: { open: dialogOpen, close: dialogClose },
};

const montar = () =>
  shallowMount(PqrDecisionesPage, {
    global: {
      stubs: { GarantiaFormDialog: GarantiaStub, Dialog: DialogStub },
    },
  });

const botonAprobar = wrapper =>
  wrapper
    .findAllComponents(Button)
    .find(b => b.props('label') === 'TICKETS.DECISIONS.APPROVE');

beforeEach(() => {
  decisionesRef.value = [];
  catalogosRef.value = { resultados: [] };
  parametrosRef.value = [];
  currentRoleRef.value = 'administrator';
  expedienteRef.value = null;
  dispatch.mockClear();
  dispatch.mockImplementation(() => Promise.resolve());
  garantiaOpen.mockClear();
  dialogOpen.mockClear();
  alert.mockClear();
});

describe('PqrDecisionesPage.vue — aprobar una propuesta (RES-01)', () => {
  const resultados = [
    { id: 20, nombre: 'Procede garantía', abre_garantia: true },
    { id: 10, nombre: 'Resuelto a favor', abre_garantia: false },
  ];

  it('aprobar una propuesta que ABRE garantía trae la ficha y abre el modal, sin POST directo', async () => {
    decisionesRef.value = [
      {
        id: 7,
        numero_radicado: '#3',
        propuesta: { id: 20, nombre: 'Procede garantía' },
      },
    ];
    catalogosRef.value = { resultados };
    // Lo que deja fetchOne en pqrInbox/getCurrent.
    expedienteRef.value = {
      id: 7,
      numero_radicado: '#3',
      datos: { producto_nombre: { valor: 'Sofá Modular' }, municipio_id: 42 },
    };

    const wrapper = montar();
    await botonAprobar(wrapper).vm.$emit('click');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('pqrInbox/fetchOne', 7);
    expect(garantiaOpen).toHaveBeenCalledWith(
      expect.objectContaining({ id: 7 }),
      20,
      expect.objectContaining({
        producto_nombre: 'Sofá Modular',
        municipio_id: 42,
        resultado_nombre: 'Procede garantía',
      })
    );
    // El POST directo (solo resultado_id) era el que daba 422 en garantías.
    expect(dispatch).not.toHaveBeenCalledWith(
      'pqrInbox/aprobarDecision',
      expect.anything()
    );
  });

  it('aprobar una propuesta que NO abre garantía pide confirmación, sin abrir el modal', async () => {
    decisionesRef.value = [
      {
        id: 8,
        numero_radicado: '#4',
        propuesta: { id: 10, nombre: 'Resuelto a favor' },
      },
    ];
    catalogosRef.value = { resultados };

    const wrapper = montar();
    await botonAprobar(wrapper).vm.$emit('click');
    await flushPromises();

    expect(garantiaOpen).not.toHaveBeenCalled();
    expect(dialogOpen).toHaveBeenCalled();
  });

  it('si la ficha no llega tras fetchOne, avisa y no abre el modal con un expediente vacío', async () => {
    decisionesRef.value = [
      {
        id: 7,
        numero_radicado: '#3',
        propuesta: { id: 20, nombre: 'Procede garantía' },
      },
    ];
    catalogosRef.value = { resultados };
    expedienteRef.value = null; // fetchOne resuelve pero getCurrent queda vacío

    const wrapper = montar();
    await botonAprobar(wrapper).vm.$emit('click');
    await flushPromises();

    expect(garantiaOpen).not.toHaveBeenCalled();
    expect(alert).toHaveBeenCalledWith('TICKETS.DECISIONS.ERROR');
  });
});
