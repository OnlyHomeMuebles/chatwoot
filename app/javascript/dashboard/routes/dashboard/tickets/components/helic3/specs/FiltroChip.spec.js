import { mount } from '@vue/test-utils';
import FiltroChip from '../FiltroChip.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const montar = (props = {}) =>
  mount(FiltroChip, {
    props: { label: 'Categoría', ...props },
    slots: { default: '<div class="panel">opciones</div>' },
    global: {
      directives: { onClickaway: {} },
      stubs: { Icon: true },
    },
  });

describe('FiltroChip.vue — filtro en forma de chip (BAN-03)', () => {
  it('inactivo muestra solo el nombre y abre su menú al hacer clic', async () => {
    const wrapper = montar();
    expect(wrapper.text()).toBe('Categoría');
    expect(wrapper.find('.panel').exists()).toBe(false);

    await wrapper.find('button').trigger('click');

    expect(wrapper.find('.panel').exists()).toBe(true);
  });

  it('activo muestra "nombre: valor" y la × emite limpiar', async () => {
    const wrapper = montar({ resumen: 'Garantía' });
    expect(wrapper.text()).toContain('Categoría: Garantía');

    const quitar = wrapper.findAll('button').at(1);
    expect(quitar.attributes('aria-label')).toContain(
      'TICKETS.INBOX.FILTERS.REMOVE'
    );
    await quitar.trigger('click');

    expect(wrapper.emitted('limpiar')).toHaveLength(1);
  });
});
