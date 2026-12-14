import { mount } from '@vue/test-utils';
import ComboBarLineChart from '../ComboBarLineChart.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

const montar = (props = {}) =>
  mount(ComboBarLineChart, {
    props: {
      categories: ['2026-01', '2026-02', '2026-03'],
      categoryLabels: ['Enero', 'Febrero', 'Marzo'],
      barData: [10, 20, 5],
      barLabel: 'Garantías',
      barAxisTitle: 'Cant.',
      lineData: [50, 75.5, 100],
      lineLabel: '% solucionadas',
      lineAxisTitle: '% solucionadas',
      ariaLabel: 'Recuento por mes',
      ...props,
    },
  });

const categorias = wrapper =>
  wrapper.findAll('[data-testid="combo-categoria"]');

describe('ComboBarLineChart.vue (IND-21)', () => {
  it('muestra las categorías en orden, por su etiqueta y no por su clave', () => {
    const wrapper = montar();

    expect(categorias(wrapper).map(c => c.attributes('aria-label'))).toEqual([
      'Enero',
      'Febrero',
      'Marzo',
    ]);
    expect(wrapper.text()).not.toContain('2026-01');
  });

  it('al hacer clic en una categoría emite su clave', async () => {
    const wrapper = montar();

    await categorias(wrapper)[1].trigger('click');

    expect(wrapper.emitted('selectCategory')).toEqual([['2026-02']]);
  });

  it('pone un título en cada eje', () => {
    const textos = montar()
      .findAll('text')
      .map(texto => texto.text());

    expect(textos).toContain('Cant.');
    expect(textos).toContain('% solucionadas');
  });

  it('con lineMax, el eje derecho llega a ese tope', () => {
    const textos = montar({ lineData: [10, 20, 30], lineMax: 100 })
      .findAll('text')
      .map(texto => texto.text());

    expect(textos).toContain('100%');
  });

  it('al pasar el cursor muestra la barra y el punto de la categoría en un tooltip propio', async () => {
    const wrapper = montar();

    await categorias(wrapper)[1].trigger('mouseenter');

    const tooltip = wrapper.find('[role="tooltip"]');
    expect(tooltip.text()).toContain('Febrero');
    expect(tooltip.text()).toContain('Garantías');
    expect(tooltip.text()).toContain('20');
    expect(tooltip.text()).toContain('75,5%');
  });
});
