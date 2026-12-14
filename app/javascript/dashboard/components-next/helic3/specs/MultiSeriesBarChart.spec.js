import { mount } from '@vue/test-utils';
import MultiSeriesBarChart from '../MultiSeriesBarChart.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, locale: { value: 'es' } }),
}));

const montar = (props = {}) =>
  mount(MultiSeriesBarChart, {
    props: {
      categories: ['T1', 'T2'],
      categoryLabels: ['T1 (Ene–Mar)', 'T2 (Abr–Jun)'],
      series: [
        { nombre: 'Calidad', valores: [3, 1] },
        { nombre: 'Transporte', valores: [0, 2] },
      ],
      ariaLabel: 'Motivo por trimestre',
      ...props,
    },
  });

const grupos = wrapper => wrapper.findAll('[data-testid="grupo-categoria"]');

describe('MultiSeriesBarChart.vue (IND-21)', () => {
  it('muestra las categorías en orden, con su etiqueta', () => {
    expect(grupos(montar()).map(g => g.attributes('aria-label'))).toEqual([
      'T1 (Ene–Mar)',
      'T2 (Abr–Jun)',
    ]);
  });

  it('pone la leyenda arriba de la gráfica, en el orden de las series', () => {
    const wrapper = montar();
    const leyenda = wrapper.element.firstElementChild;

    expect(leyenda.tagName).toBe('DIV');
    expect(leyenda.textContent).toMatch(/Calidad[\s\S]*Transporte/);
  });

  it('al hacer clic en una barra emite la categoría y la serie', async () => {
    const wrapper = montar();

    await grupos(wrapper)[1].find('[data-serie="Transporte"]').trigger('click');

    expect(wrapper.emitted('selectCategory')).toEqual([['T2', 'Transporte']]);
  });

  it('un clic en el espacio libre de la categoría emite la categoría sin serie', async () => {
    const wrapper = montar();

    await grupos(wrapper)[0].trigger('click');

    expect(wrapper.emitted('selectCategory')).toEqual([['T1', null]]);
  });

  it('al pasar el cursor por una barra muestra su serie y valor en un tooltip propio', async () => {
    const wrapper = montar();

    await grupos(wrapper)[0]
      .find('[data-serie="Calidad"]')
      .trigger('mouseenter');

    const tooltip = wrapper.find('[role="tooltip"]');
    expect(tooltip.text()).toContain('T1 (Ene–Mar)');
    expect(tooltip.text()).toContain('Calidad');
    expect(tooltip.text()).toContain('3');
  });
});
