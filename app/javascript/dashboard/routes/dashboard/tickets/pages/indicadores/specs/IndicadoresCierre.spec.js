import { mount, shallowMount, flushPromises } from '@vue/test-utils';
import IndicadoresPage from '../../IndicadoresPage.vue';
import CargaTab from '../CargaTab.vue';
import GarantiasTab from '../GarantiasTab.vue';

// IND-29: cierre frente al Dash CX -- pestañas (D3), tipos de carga (D4) y
// "Ver caso" al expediente.
const { cargasStore, indicadoresStore } = vi.hoisted(() => ({
  cargasStore: {
    getCargas: [],
    getUIFlags: { isFetching: false, isSubiendo: false },
    fetchCargas: vi.fn().mockResolvedValue(),
  },
  indicadoresStore: {
    getGarantias: null,
    getGarantiasCasos: null,
    getUIFlags: {},
    fetchGarantias: vi.fn().mockResolvedValue(),
    fetchGarantiasCasos: vi.fn().mockResolvedValue(),
  },
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

vi.mock('vue-router', () => ({
  useRoute: () => ({
    name: 'helic3_indicadores_garantias',
    params: { accountId: '7' },
  }),
}));

vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: { value: true } }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn().mockResolvedValue() }),
  useMapGetter: () => ({ value: {} }),
}));

vi.mock('dashboard/store/helic3/cargas', () => ({
  useCargasStore: () => cargasStore,
}));

vi.mock('dashboard/store/helic3/indicadores', () => ({
  useIndicadoresStore: () => indicadoresStore,
}));

const RouterLink = {
  name: 'RouterLink',
  props: ['to'],
  template: '<a><slot /></a>',
};
const stubs = { 'router-link': RouterLink, 'router-view': true };

describe('Indicadores: cierre frente al Dash CX (IND-29)', () => {
  it('las pestañas son las del Dash CX, sin "Todas las PQR"', () => {
    const wrapper = shallowMount(IndicadoresPage, { global: { stubs } });

    expect(
      wrapper.findAllComponents(RouterLink).map(tab => tab.props('to').name)
    ).toEqual([
      'helic3_indicadores_garantias',
      'helic3_indicadores_pqr',
      'helic3_indicadores_devoluciones',
      'helic3_indicadores_carga',
    ]);
  });

  it('Carga de datos solo ofrece Facturas y Devoluciones', () => {
    const wrapper = mount(CargaTab);

    expect(wrapper.findAll('nav button').map(boton => boton.text())).toEqual([
      'HELIC3_INDICADORES.CARGA.TIPO_FACTURAS',
      'HELIC3_INDICADORES.CARGA.TIPO_DEVOLUCIONES',
    ]);
  });

  it('"Ver caso" abre el expediente aunque el caso no tenga conversación', async () => {
    indicadoresStore.getGarantias = {
      kpis: {
        garantias: 1,
        solucionadas: 0,
        en_proceso: 1,
        productos: 1,
        facturas: 0,
        ratio: 0,
      },
      ...Object.fromEntries(
        [
          'mensual',
          'trimestral',
          'por_centro',
          'centro_por_mes',
          'por_motivo',
          'por_detalle',
          'por_proceso',
          'por_producto',
          'productos_disponibles',
          'motivo_por_trimestre',
          'motivo_por_mes',
          'detalle_por_trimestre',
          'detalle_por_mes',
        ].map(clave => [clave, []])
      ),
      sin_producto: 0,
    };
    indicadoresStore.getGarantiasCasos = {
      casos: [
        {
          id: 3,
          ticket_id: 42,
          numero_radicado: '3',
          cliente: 'Ana Pérez',
          centro_operacion: 'OM CALI SUR',
          proceso: null,
          etapa: 'en_gestion',
          vencimiento: { estado: 'verde', saldo_dias_habiles: 4 },
        },
      ],
      pagina: 1,
      paginas: 1,
      total: 1,
    };
    const wrapper = shallowMount(GarantiasTab, { global: { stubs } });
    await flushPromises();

    const verCaso = wrapper
      .findAllComponents(RouterLink)
      .find(enlace =>
        enlace.text().includes('HELIC3_INDICADORES.GARANTIAS.CASES.VIEW_CASE')
      );
    expect(verCaso.props('to')).toEqual({
      name: 'helic3_pqr_detail',
      params: { accountId: '7', id: 42 },
    });
    expect(wrapper.text()).toContain('Ana Pérez');
  });
});
