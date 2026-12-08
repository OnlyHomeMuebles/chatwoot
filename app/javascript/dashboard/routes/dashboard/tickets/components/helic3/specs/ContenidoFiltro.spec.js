import { mount } from '@vue/test-utils';
import ContenidoFiltro from '../ContenidoFiltro.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const LISTAS = {
  etapa_id: [{ value: 4, label: 'En gestión', count: 2 }],
  garantia_estado: [],
  garantia_proceso_id: [],
  assignee_id: [],
};

const montar = (clave, filtros = {}) =>
  mount(ContenidoFiltro, {
    props: {
      clave,
      filtros: { q: '', etapa_id: '', ...filtros },
      listas: LISTAS,
    },
  });

describe('ContenidoFiltro.vue — el filtro de la barra y de la columna (BAN-10)', () => {
  it('una lista aplica el valor y avisa que ya puede cerrar', async () => {
    const wrapper = montar('etapa_id');

    await wrapper
      .findAll('button')
      .find(b => b.text().startsWith('En gestión'))
      .trigger('click');

    expect(wrapper.emitted('cambiar')).toEqual([[{ etapa_id: 4 }]]);
    expect(wrapper.emitted('listo')).toHaveLength(1);
  });

  it('la búsqueda de la columna Cliente escribe q sin cerrar', async () => {
    const wrapper = montar('q', { q: 'per' });

    expect(wrapper.find('input').element.value).toBe('per');
    await wrapper.find('input').setValue('perez');

    expect(wrapper.emitted('cambiar')).toEqual([[{ q: 'perez' }]]);
    expect(wrapper.emitted('listo')).toBeUndefined();
  });
});
