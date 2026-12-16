import {
  enableAutoUnmount,
  flushPromises,
  shallowMount,
} from '@vue/test-utils';
import { ref } from 'vue';
import PqrCatalogosPage from '../PqrCatalogosPage.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import FormatosPanel from '../../components/helic3/formatos/FormatosPanel.vue';
import CorreosPanel from '../../components/helic3/correos/CorreosPanel.vue';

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

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter => {
    if (getter === 'pqrCatalogos/getCatalogo')
      return ref(tipo => catalogos[tipo] || []);
    if (getter === 'pqrCatalogos/getParametros') return ref([{ id: 1 }]);
    if (getter === 'helic3Formatos/getFormatos') return ref([{ id: 1 }]);
    if (getter === 'helic3Correos/getPlantillas')
      return ref([{ id: 1 }, { id: 2 }]);
    if (getter === 'getCurrentRole') return ref('administrator');
    return ref({ isFetching: false, isSaving: false }); // getUIFlags
  },
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

// CIU-05: el selector de ciudad del catálogo DANE sale de este endpoint (igual que CIU-04).
const municipiosApi = vi.fn(() =>
  Promise.resolve({
    data: {
      departamentos: [{ id: 1, nombre: 'Valle del Cauca' }],
      municipios: [{ id: 76, nombre: 'Cali', departamento_id: 1 }],
    },
  })
);
vi.mock('dashboard/api/tickets', () => ({
  default: { municipios: (...args) => municipiosApi(...args) },
}));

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
// insignia de conteo de la cabecera del panel (el bloque del titulo no lleva spans)
const insigniaPanel = wrapper =>
  wrapper.find('h2').element.closest('.border-b').querySelector('span');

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

  it('cada entrada muestra su conteo', () => {
    const wrapper = montar();
    const conteo = tab => entrada(wrapper, tab).findAll('span')[1].text();
    expect(conteo('CATEGORIAS')).toBe('2');
    expect(conteo('TIPOS')).toBe('3');
    expect(conteo('MOTIVOS_DEVOLUCION')).toBe('0');
    expect(conteo('PARAMETROS')).toBe('1');
    expect(conteo('FORMATOS')).toBe('1');
    expect(conteo('CORREOS')).toBe('2');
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
    expect(tituloPanel(wrapper)).toBe('TICKETS.ADMIN.TABS.CATEGORIAS');
    expect(insigniaPanel(wrapper).textContent.trim()).toBe('2');
    await cabeceraDe(grupos(wrapper)[0]).trigger('click');
    expect(tituloPanel(wrapper)).toBe('TICKETS.ADMIN.TABS.CATEGORIAS');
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

  // CIU-05: la cobertura se liga a una ciudad del catálogo DANE, elegida de ese
  // catálogo (ComboBox con búsqueda), no escrita a mano; se guarda su municipio_id.
  it('coberturas: el municipio se elige del catálogo DANE (CIU-05)', async () => {
    const wrapper = montar();
    await flushPromises();
    await entrada(wrapper, 'COBERTURAS_CIUDAD').trigger('click');

    const combo = wrapper.findComponent(ComboBox);
    expect(combo.exists()).toBe(true);
    expect(combo.props('options')).toContainEqual({
      value: 76,
      label: 'Cali (Valle del Cauca)',
    });
  });
});
