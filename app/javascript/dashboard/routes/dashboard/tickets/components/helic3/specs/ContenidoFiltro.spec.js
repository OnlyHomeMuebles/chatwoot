import { mount } from '@vue/test-utils';
import ContenidoFiltro from '../ContenidoFiltro.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const LISTAS = {
  etapa_id: [{ value: 4, label: 'En gestión', count: 2 }],
  garantia_estado: [
    'en_proceso',
    'finalizada',
    'sin_garantia',
    'con_garantia',
  ].map(value => ({ value, label: value, count: 1 })),
  garantia_proceso_id: [{ value: 3, label: 'Recolección', count: 1 }],
  assignee_id: [],
  plazo: [{ value: 'vencida', label: 'Vencida', count: 1 }],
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

  it('Vencimiento: elegir un estado quita el alias vencidas; «Vence entre» no cierra', async () => {
    const wrapper = montar('plazo', {
      plazo: '',
      vencidas: false,
      vence_desde: '',
      vence_hasta: '2026-12-15',
    });

    expect(wrapper.text()).toContain('TICKETS.INBOX.SORT.SECTIONS.DEADLINE');
    expect(wrapper.text()).toContain('TICKETS.INBOX.DEADLINE.DUE_BETWEEN');
    const [desde] = wrapper.findAll('input[type="date"]');
    expect(desde.attributes('max')).toBe('2026-12-15');
    await desde.setValue('2026-12-10');
    expect(wrapper.emitted('cambiar')).toEqual([
      [{ vence_desde: '2026-12-10' }],
    ]);
    expect(wrapper.emitted('listo')).toBeUndefined();

    await wrapper
      .findAll('button')
      .find(b => b.text().startsWith('Vencida'))
      .trigger('click');
    expect(wrapper.emitted('cambiar').at(-1)).toEqual([
      { plazo: 'vencida', vencidas: false },
    ]);
    expect(wrapper.emitted('listo')).toHaveLength(1);
  });

  it('Garantía: el estado va en una rejilla 2×2 y «Sin garantía» quita el proceso', async () => {
    const wrapper = montar('garantia', {
      garantia_estado: 'en_proceso',
      garantia_proceso_id: 3,
    });

    const rejilla = wrapper.find('.grid-cols-2').findAll('button');
    expect(rejilla.map(b => b.text())).toEqual([
      'TICKETS.INBOX.WARRANTY_FILTER.ALL',
      'en_proceso',
      'finalizada',
      'sin_garantia',
    ]);
    expect(rejilla.map(b => b.attributes('aria-pressed'))).toEqual([
      'false',
      'true',
      'false',
      'false',
    ]);

    await rejilla[3].trigger('click');
    expect(wrapper.emitted('cambiar')).toEqual([
      [{ garantia_estado: 'sin_garantia', garantia_proceso_id: '' }],
    ]);
    expect(wrapper.emitted('listo')).toBeUndefined();
  });
});
