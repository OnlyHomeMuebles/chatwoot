import { mount } from '@vue/test-utils';
import HorizontalBarChart from '../HorizontalBarChart.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

const items = [
  { clave: 1, etiqueta: 'Manizales', valor: 2.5 },
  { clave: 2, etiqueta: 'Pereira', valor: 7.25 },
  { clave: 3, etiqueta: 'Armenia', valor: 4 },
];

const montar = (props = {}) =>
  mount(HorizontalBarChart, {
    props: {
      items,
      format: 'porcentaje',
      valueLabel: 'Ratio',
      ariaLabel: 'Ratio por tienda',
      ...props,
    },
  });

const barras = wrapper => wrapper.findAll('[data-testid="barra-horizontal"]');

describe('HorizontalBarChart.vue (IND-21)', () => {
  it('ordena las barras de mayor a menor', () => {
    const etiquetas = barras(montar()).map(barra =>
      barra.attributes('aria-label')
    );

    expect(etiquetas).toEqual(['Pereira', 'Armenia', 'Manizales']);
  });

  it('al hacer clic en una barra emite la clave de su fila', async () => {
    const wrapper = montar();

    await barras(wrapper)[0].trigger('click');

    expect(wrapper.emitted('select')).toEqual([[2]]);
  });

  it('sin clave, emite la etiqueta', async () => {
    const wrapper = montar({
      items: [{ etiqueta: 'Cama Barcelona', valor: 4 }],
      format: 'numero',
    });

    await barras(wrapper)[0].trigger('click');

    expect(wrapper.emitted('select')).toEqual([['Cama Barcelona']]);
  });

  it('mide max(280, filas × 30) px de alto', () => {
    expect(montar().find('svg').attributes('height')).toBe('280');

    const muchas = Array.from({ length: 20 }, (_, indice) => ({
      etiqueta: `Producto ${indice}`,
      valor: indice,
    }));
    expect(montar({ items: muchas }).find('svg').attributes('height')).toBe(
      '600'
    );
  });

  it('al pasar el cursor muestra el valor con su formato en un tooltip propio', async () => {
    const wrapper = montar();

    await barras(wrapper)[0].trigger('mouseenter');

    const tooltip = wrapper.find('[role="tooltip"]');
    expect(tooltip.text()).toContain('Pereira');
    expect(tooltip.text()).toContain('Ratio');
    expect(tooltip.text()).toContain('7,25%');

    await barras(wrapper)[0].trigger('mouseleave');
    expect(wrapper.find('[role="tooltip"]').exists()).toBe(false);
  });

  it('sin filas muestra "sin datos" en vez de la gráfica', () => {
    const wrapper = montar({ items: [] });

    expect(wrapper.find('svg').exists()).toBe(false);
    expect(wrapper.text()).toContain('HELIC3_INDICADORES.EMPTY');
  });
});
