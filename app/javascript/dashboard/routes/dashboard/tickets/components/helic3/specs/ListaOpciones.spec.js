import { mount } from '@vue/test-utils';
import ListaOpciones from '../ListaOpciones.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const OPCIONES = [
  { value: 1, label: 'Bogotá', count: 4 },
  { value: 2, label: 'Medellín', count: null },
  { value: 3, label: 'Cali', count: 0 },
];

const montar = props =>
  mount(ListaOpciones, { props: { opciones: OPCIONES, ...props } });

const botones = wrapper => wrapper.findAll('button');

describe('ListaOpciones.vue — opciones de un filtro (BAN-09)', () => {
  it('pone «Todas» primero y marca con ✓ la elegida', () => {
    const wrapper = montar({ todos: 'Todas', seleccionado: '2' });

    expect(botones(wrapper).map(b => b.text())).toEqual([
      'Todas',
      'Bogotá4',
      'Medellín',
      'Cali0',
    ]);
    const elegidas = botones(wrapper).filter(
      b => b.attributes('aria-pressed') === 'true'
    );
    expect(elegidas.map(b => b.text())).toEqual(['Medellín']);
    expect(elegidas[0].find('.i-lucide-check').exists()).toBe(true);
  });

  it('sin valor elegido marca «Todas»', () => {
    const wrapper = montar({ todos: 'Todas' });

    expect(botones(wrapper)[0].attributes('aria-pressed')).toBe('true');
  });

  it('con varios valores marca cada uno', () => {
    const wrapper = montar({ seleccionado: [1, 3] });

    expect(botones(wrapper).map(b => b.attributes('aria-pressed'))).toEqual([
      'true',
      'false',
      'true',
    ]);
  });

  it('emite el valor de la opción elegida', async () => {
    const wrapper = montar({ todos: 'Todas' });

    await botones(wrapper)[2].trigger('click');
    await botones(wrapper)[0].trigger('click');

    expect(wrapper.emitted('elegir')).toEqual([[2], ['']]);
  });

  it('el buscador ignora tildes y mayúsculas', async () => {
    const wrapper = montar({ todos: 'Todas', buscador: true });

    await wrapper.find('input').setValue('MEDELLIN');
    expect(botones(wrapper).map(b => b.text())).toEqual(['Medellín']);

    await wrapper.find('input').setValue('zzz');
    expect(botones(wrapper)).toHaveLength(0);
    expect(wrapper.text()).toContain('TICKETS.INBOX.FILTERS.NO_MATCHES');
  });
});
