import { shallowMount, mount, flushPromises } from '@vue/test-utils';
import Button from 'dashboard/components-next/button/Button.vue';
import KpiCard from 'dashboard/components-next/helic3/KpiCard.vue';
import HorizontalBarChart from 'dashboard/components-next/helic3/HorizontalBarChart.vue';
import MultiSeriesBarChart from 'dashboard/components-next/helic3/MultiSeriesBarChart.vue';
import DevolucionesTab from '../DevolucionesTab.vue';

// IND-28: pestaña Devoluciones del Dash CX sobre el Excel de devoluciones de dinero.
const { fetchDevoluciones } = vi.hoisted(() => ({
  fetchDevoluciones: vi.fn().mockResolvedValue(),
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

let devolucionesRef;

vi.mock('dashboard/store/helic3/indicadores', () => ({
  useIndicadoresStore: () => ({
    get getDevoluciones() {
      return devolucionesRef;
    },
    get getUIFlags() {
      return { isFetchingDevoluciones: false };
    },
    fetchDevoluciones,
  }),
}));

const ANIO_ACTUAL = new Date().getFullYear();

const indicadores = () => ({
  anios_disponibles: [ANIO_ACTUAL],
  opciones: { tiendas: ['OM CALI SUR'], motivos: ['Calidad'] },
  kpis: {
    devoluciones: 2,
    valor_total: 40000,
    promedio: 20000,
    tiendas_afectadas: 1,
  },
  mensual: [
    {
      periodo: `${ANIO_ACTUAL}-03`,
      cantidad: 2,
      valor_facturacion: 1000000,
      valor_devuelto: 40000,
      pct_dev_fact: 4,
      promedio: 20000,
    },
  ],
  por_tienda: [
    {
      etiqueta: 'OM CALI SUR',
      valor: 'OM CALI SUR',
      cantidad: 1,
      valor_facturacion: 1000000,
      valor_devuelto: 30000,
      pct_dev_fact: 3,
      pct_participacion: 75,
    },
    {
      etiqueta: null,
      valor: null,
      cantidad: 1,
      valor_facturacion: null,
      valor_devuelto: 10000,
      pct_dev_fact: null,
      pct_participacion: 25,
    },
  ],
  por_motivo: [
    {
      etiqueta: 'Calidad',
      valor: 'Calidad',
      cantidad: 1,
      valor_total: 30000,
      pct_total: 75,
    },
    {
      etiqueta: null,
      valor: null,
      cantidad: 1,
      valor_total: 10000,
      pct_total: 25,
    },
  ],
  motivo_por_trimestre: [
    { motivo: 'Calidad', t1: 1, t2: 0, t3: 0, t4: 0, total: 1 },
    { motivo: null, t1: 1, t2: 0, t3: 0, t4: 0, total: 1 },
  ],
  motivo_por_mes: [
    { motivo: 'Calidad', periodo: `${ANIO_ACTUAL}-03`, cantidad: 1 },
    { motivo: null, periodo: `${ANIO_ACTUAL}-03`, cantidad: 1 },
  ],
});

const montar = () => mount(DevolucionesTab);
const ultimaConsulta = () => fetchDevoluciones.mock.calls.at(-1)[0];
const tablas = wrapper => wrapper.findAll('table');

describe('DevolucionesTab.vue: devoluciones de dinero (IND-28)', () => {
  beforeEach(() => {
    fetchDevoluciones.mockClear();
    devolucionesRef = indicadores();
  });

  it('al montar pide el año en curso, sin otros filtros', () => {
    montar();

    expect(fetchDevoluciones).toHaveBeenCalledWith({ anio: ANIO_ACTUAL });
  });

  it('muestra las cuatro tarjetas del Dash CX, con los valores en pesos', () => {
    const tarjetas = montar().findAllComponents(KpiCard);

    expect(tarjetas.map(tarjeta => tarjeta.props('valor'))).toEqual([
      '2',
      '$40.000',
      '$20.000',
      '1',
    ]);
  });

  it('"Devoluciones por mes" muestra el mes por nombre, sus columnas y la fila Total', () => {
    const tabla = tablas(montar())[0].text();

    expect(tabla).toContain('Marzo');
    expect(tabla).not.toContain(`${ANIO_ACTUAL}-03`);
    expect(tabla).toContain('$1.000.000');
    expect(tabla).toContain('4%');
    expect(tabla).toContain('HELIC3_INDICADORES.DEVOLUCIONES.TOTAL_COLUMN');
  });

  it('"Por tienda" muestra la fila Sin tienda con guion donde no hay facturación', () => {
    const filas = tablas(montar())[1].findAll('tbody tr');
    const sinTienda = filas[1].text();

    expect(sinTienda).toContain('HELIC3_INDICADORES.DEVOLUCIONES.NO_STORE');
    expect(sinTienda).toContain('—');
    expect(filas.at(-1).text()).toContain('100%');
  });

  it('un clic en la tienda la filtra y otro clic quita el filtro', async () => {
    const wrapper = montar();
    const boton = () =>
      tablas(wrapper)[1]
        .findAll('button')
        .find(item => item.text() === 'OM CALI SUR');

    await boton().trigger('click');
    await flushPromises();
    expect(ultimaConsulta()).toEqual({
      anio: ANIO_ACTUAL,
      tienda: 'OM CALI SUR',
    });

    await boton().trigger('click');
    await flushPromises();
    expect(ultimaConsulta()).toEqual({ anio: ANIO_ACTUAL });
  });

  it('un clic en un mes de "Valor devuelto por mes" filtra el mes de devolución', async () => {
    const wrapper = montar();

    wrapper
      .findAllComponents(MultiSeriesBarChart)[0]
      .vm.$emit('selectCategory', `${ANIO_ACTUAL}-03`);
    await flushPromises();

    expect(ultimaConsulta()).toEqual({ anio: ANIO_ACTUAL, mes_devolucion: 3 });
  });

  it('las barras de "Sin tienda" y "Sin motivo" no filtran', async () => {
    const wrapper = montar();
    const [tiendas, motivos] = wrapper.findAllComponents(HorizontalBarChart);

    tiendas.vm.$emit('select', tiendas.props('items')[1].clave);
    motivos.vm.$emit('select', motivos.props('items')[1].clave);
    await flushPromises();

    expect(fetchDevoluciones).toHaveBeenCalledTimes(1);
  });

  it('limpiar filtros vuelve al año en curso y cierra el trimestre abierto', async () => {
    const wrapper = montar();
    await wrapper.find('[data-testid="abrir-trimestre"]').trigger('click');
    await wrapper.findAll('select')[3].setValue('Calidad');
    await flushPromises();
    expect(wrapper.find('[data-testid="abrir-trimestre"]').exists()).toBe(
      false
    );

    const limpiar = wrapper
      .findAll('button')
      .find(boton => boton.text() === 'HELIC3_INDICADORES.FILTERS.CLEAR');
    await limpiar.trigger('click');
    await flushPromises();

    expect(ultimaConsulta()).toEqual({ anio: ANIO_ACTUAL });
    expect(wrapper.find('[data-testid="abrir-trimestre"]').exists()).toBe(true);
  });

  // Viene de DevolucionesTab.spec.js (IND-06): la pestaña nueva lo conserva.
  it('muestra un aviso de error con boton de reintentar cuando el fetch falla, y reintentar vuelve a pedir', async () => {
    fetchDevoluciones.mockRejectedValueOnce(new Error('500'));
    const wrapper = shallowMount(DevolucionesTab);
    await flushPromises();

    expect(wrapper.text()).toContain('HELIC3_INDICADORES.ERROR');
    const reintentar = wrapper
      .findAllComponents(Button)
      .find(boton => boton.props('label') === 'HELIC3_INDICADORES.RETRY');
    expect(reintentar).toBeTruthy();

    fetchDevoluciones.mockClear();
    fetchDevoluciones.mockResolvedValueOnce();
    await reintentar.vm.$emit('click');

    expect(fetchDevoluciones).toHaveBeenCalledTimes(1);
  });

  it('sin devoluciones muestra el aviso que manda a Carga de datos', () => {
    devolucionesRef = {
      ...indicadores(),
      kpis: {
        devoluciones: 0,
        valor_total: 0,
        promedio: 0,
        tiendas_afectadas: 0,
      },
    };

    expect(montar().text()).toContain('HELIC3_INDICADORES.DEVOLUCIONES.EMPTY');
  });
});
