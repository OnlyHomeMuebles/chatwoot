import {
  enableAutoUnmount,
  flushPromises,
  shallowMount,
} from '@vue/test-utils';
import { ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import PqrCatalogosPage from '../PqrCatalogosPage.vue';
import FormatosPanel from '../../components/helic3/formatos/FormatosPanel.vue';
import CorreosPanel from '../../components/helic3/correos/CorreosPanel.vue';
import TablaCatalogo from '../../components/helic3/catalogos/TablaCatalogo.vue';
import ModalCatalogo from '../../components/helic3/catalogos/ModalCatalogo.vue';
import ParametrosPanel from '../../components/helic3/parametros/ParametrosPanel.vue';

const catalogos = {
  categorias: [{ id: 1 }, { id: 2 }],
  tipos: [{ id: 1 }, { id: 2 }, { id: 3 }],
  coberturas_ciudad: [
    {
      id: 5,
      nombre: 'Cali',
      codigo: 'cali',
      activo: true,
      posicion: 1,
      origen_ruta: '',
      tecnico_propio: false,
      municipio_id: null,
    },
  ],
};
const dispatch = vi.fn().mockResolvedValue();
let rol = 'administrator';

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter => {
    if (getter === 'pqrCatalogos/getCatalogo')
      return ref(tipo => catalogos[tipo] || []);
    if (getter === 'pqrCatalogos/getParametros') return ref([{ id: 1 }]);
    if (getter === 'helic3Formatos/getFormatos') return ref([{ id: 1 }]);
    if (getter === 'helic3Correos/getPlantillas')
      return ref([{ id: 1 }, { id: 2 }]);
    if (getter === 'getCurrentRole') return ref(rol);
    return ref({ isFetching: false, isSaving: false }); // getUIFlags
  },
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

enableAutoUnmount(afterEach);

const montar = () => shallowMount(PqrCatalogosPage);

const grupos = wrapper => wrapper.findAll('aside section');
const cabeceraDe = grupo => grupo.find('button[aria-expanded]');
const entradasDe = grupo => grupo.findAll('button:not([aria-expanded])');
const entrada = (wrapper, tab) =>
  wrapper
    .findAll('aside button:not([aria-expanded])')
    .find(b => b.text().startsWith(`TICKETS.ADMIN.TABS.${tab}`));
const tituloPanel = wrapper => wrapper.find('h2').text();
describe('PqrCatalogosPage.vue — menú lateral agrupado (ADM-03)', () => {
  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
  });

  it('pinta los cuatro grupos en orden', () => {
    const wrapper = montar();
    expect(grupos(wrapper).map(g => cabeceraDe(g).text())).toEqual([
      'TICKETS.ADMIN.GROUPS.PQR',
      'TICKETS.ADMIN.GROUPS.GARANTIA',
      'TICKETS.ADMIN.GROUPS.DEVOLUCION',
      'TICKETS.ADMIN.GROUPS.CONFIGURACION',
    ]);
  });

  it('Configuración general lista Parámetros, Formatos y Correos', () => {
    const wrapper = montar();
    const config = grupos(wrapper)[3];
    expect(entradasDe(config).map(b => b.find('span.truncate').text())).toEqual(
      [
        'TICKETS.ADMIN.TABS.PARAMETROS',
        'TICKETS.ADMIN.TABS.FORMATOS',
        'TICKETS.ADMIN.TABS.CORREOS',
      ]
    );
  });

  // ADM-05: los conteos salen del menú y pasan al título del panel.
  it('el conteo va en el título del panel y no en el menú', async () => {
    const wrapper = montar();
    expect(entrada(wrapper, 'CATEGORIAS').text()).toBe(
      'TICKETS.ADMIN.TABS.CATEGORIAS'
    );
    const tituloDe = async tab => {
      await entrada(wrapper, tab).trigger('click');
      return tituloPanel(wrapper);
    };
    expect(await tituloDe('TIPOS')).toBe('TICKETS.ADMIN.TABS.TIPOS · 3');
    expect(await tituloDe('MOTIVOS_DEVOLUCION')).toBe(
      'TICKETS.ADMIN.TABS.MOTIVOS_DEVOLUCION · 0'
    );
    expect(await tituloDe('PARAMETROS')).toBe(
      'TICKETS.ADMIN.TABS.PARAMETROS · 1'
    );
    expect(await tituloDe('CORREOS')).toBe('TICKETS.ADMIN.TABS.CORREOS · 2');
  });

  it('el título del grupo lo pliega y lo despliega', async () => {
    const wrapper = montar();
    const garantia = () => grupos(wrapper)[1];
    expect(cabeceraDe(garantia()).attributes('aria-expanded')).toBe('true');
    expect(entradasDe(garantia())).toHaveLength(3);

    await cabeceraDe(garantia()).trigger('click');
    expect(cabeceraDe(garantia()).attributes('aria-expanded')).toBe('false');
    expect(entradasDe(garantia())).toHaveLength(0);

    await cabeceraDe(garantia()).trigger('click');
    expect(cabeceraDe(garantia()).attributes('aria-expanded')).toBe('true');
    expect(entradasDe(garantia())).toHaveLength(3);
  });

  it('plegar el grupo de la sección elegida no cambia el panel', async () => {
    const wrapper = montar();
    expect(tituloPanel(wrapper)).toBe('TICKETS.ADMIN.TABS.CATEGORIAS · 2');
    await cabeceraDe(grupos(wrapper)[0]).trigger('click');
    expect(tituloPanel(wrapper)).toBe('TICKETS.ADMIN.TABS.CATEGORIAS · 2');
  });

  it('solo la entrada elegida lleva aria-current="page"', async () => {
    const wrapper = montar();
    await entrada(wrapper, 'TIPOS').trigger('click');
    const actuales = wrapper.findAll('aside [aria-current="page"]');
    expect(actuales).toHaveLength(1);
    expect(actuales[0].text()).toContain('TICKETS.ADMIN.TABS.TIPOS');
  });

  it('Formatos y Correos siguen montando su panel', async () => {
    const wrapper = montar();
    await entrada(wrapper, 'FORMATOS').trigger('click');
    expect(wrapper.findComponent(FormatosPanel).exists()).toBe(true);
    await entrada(wrapper, 'CORREOS').trigger('click');
    expect(wrapper.findComponent(CorreosPanel).exists()).toBe(true);
  });
});

describe('PqrCatalogosPage.vue — tabla y modal (ADM-05)', () => {
  const tabla = wrapper => wrapper.findComponent(TablaCatalogo);
  const montarCargado = async () => {
    const wrapper = montar();
    await flushPromises();
    return wrapper;
  };
  const registro = { id: 1, activo: true, genera_radicado: true };
  const escrituras = () =>
    dispatch.mock.calls.filter(([accion]) => !accion.includes('fetch'));

  beforeEach(() => {
    rol = 'administrator';
    dispatch.mockReset();
    dispatch.mockResolvedValue();
  });

  it('la tabla no desaparece mientras se recarga el catálogo', async () => {
    const wrapper = montar();
    expect(tabla(wrapper).exists()).toBe(false); // primera carga
    await flushPromises();
    expect(tabla(wrapper).exists()).toBe(true);

    dispatch.mockReturnValue(new Promise(() => {}));
    tabla(wrapper).vm.$emit('alternarSic', registro);
    await flushPromises();
    expect(tabla(wrapper).exists()).toBe(true);
  });

  it('apagar Reporte SIC guarda al momento solo ese campo', async () => {
    const wrapper = await montarCargado();
    tabla(wrapper).vm.$emit('alternarSic', registro);
    expect(escrituras()).toEqual([
      [
        'pqrCatalogos/updateCatalogo',
        { tipo: 'categorias', id: 1, data: { genera_radicado: false } },
      ],
    ]);
  });

  it('desactivar y activar cambian el estado', async () => {
    const wrapper = await montarCargado();
    tabla(wrapper).vm.$emit('alternarActivo', registro);
    tabla(wrapper).vm.$emit('alternarActivo', { id: 2, activo: false });
    expect(escrituras().map(([, carga]) => [carga.id, carga.data])).toEqual([
      [1, { activo: false }],
      [2, { activo: true }],
    ]);
  });

  it('borrar espera la confirmación y muestra la causa si está en uso', async () => {
    const open = vi.fn();
    const Dialog = {
      name: 'Dialog',
      props: ['type'],
      methods: { open, close: vi.fn() },
      template: '<div />',
    };
    const wrapper = shallowMount(PqrCatalogosPage, {
      global: { stubs: { Dialog } },
    });
    await flushPromises();
    tabla(wrapper).vm.$emit('borrar', registro);
    expect(open).toHaveBeenCalled();
    expect(escrituras()).toEqual([]);

    dispatch.mockRejectedValue({
      response: { status: 422, data: { error: 'Está en uso' } },
    });
    wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('type') === 'alert')
      .vm.$emit('confirm');
    await flushPromises();
    expect(escrituras()).toEqual([
      ['pqrCatalogos/deleteCatalogo', { tipo: 'categorias', id: 1 }],
    ]);
    expect(useAlert).toHaveBeenLastCalledWith('Está en uso');
  });

  it('un agente recibe la tabla en solo lectura', async () => {
    rol = 'agent';
    const wrapper = await montarCargado();
    expect(tabla(wrapper).props('editable')).toBe(false);
  });

  it('Formatos y Parámetros no montan el modal de catálogos', async () => {
    const wrapper = await montarCargado();
    expect(wrapper.findComponent(ModalCatalogo).exists()).toBe(true);
    await entrada(wrapper, 'FORMATOS').trigger('click');
    expect(wrapper.findComponent(ModalCatalogo).exists()).toBe(false);
  });
});

describe('PqrCatalogosPage.vue — parámetros sin guardar (ADM-06)', () => {
  it('se conservan al cambiar de sección y la entrada muestra un punto', async () => {
    rol = 'administrator';
    dispatch.mockResolvedValue();
    const wrapper = montar();
    await flushPromises();
    const punto = () => entrada(wrapper, 'PARAMETROS').find('[role="img"]');
    await entrada(wrapper, 'PARAMETROS').trigger('click');
    expect(punto().exists()).toBe(false);

    wrapper
      .findComponent(ParametrosPanel)
      .vm.$emit('editar', { id: 1, valor: '8' }, '9');
    await entrada(wrapper, 'TIPOS').trigger('click');
    expect(punto().exists()).toBe(true);

    await entrada(wrapper, 'PARAMETROS').trigger('click');
    expect(wrapper.findComponent(ParametrosPanel).props('ediciones')).toEqual({
      1: '9',
    });
  });
});
