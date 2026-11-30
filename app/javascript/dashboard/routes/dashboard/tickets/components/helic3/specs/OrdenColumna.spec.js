import { mount } from '@vue/test-utils';
import OrdenColumna from '../OrdenColumna.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const montar = (orden = { sort: '', direction: '' }) =>
  mount(OrdenColumna, {
    props: { label: 'Cliente', columna: 'cliente', orden },
    global: {
      directives: { onClickaway: {} },
      stubs: {
        Icon: { props: ['icon'], template: '<i :data-icon="icon" />' },
        DropdownMenu: {
          props: ['menuItems'],
          emits: ['action'],
          template: `<div class="menu"><button v-for="item in menuItems" :key="item.value"
            :data-value="item.value" :data-selected="item.isSelected"
            @click="$emit('action', item)">{{ item.label }}</button></div>`,
        },
      },
    },
  });

describe('OrdenColumna.vue — encabezado ordenable de la bandeja (BAN-03)', () => {
  it('el menu esta cerrado hasta hacer clic en el nombre de la columna', async () => {
    const wrapper = montar();
    expect(wrapper.find('.menu').exists()).toBe(false);

    await wrapper.find('button').trigger('click');

    const opciones = wrapper.findAll('.menu button').map(b => b.text());
    expect(opciones).toEqual([
      'TICKETS.INBOX.SORT.ASC',
      'TICKETS.INBOX.SORT.DESC',
      'TICKETS.INBOX.SORT.DEFAULT',
    ]);
  });

  it('emite la direccion elegida y cierra el menu', async () => {
    const wrapper = montar();
    await wrapper.find('button').trigger('click');

    await wrapper.find('.menu [data-value="desc"]').trigger('click');

    expect(wrapper.emitted('ordenar')).toEqual([['desc']]);
    expect(wrapper.find('.menu').exists()).toBe(false);
  });

  it('"Por defecto" emite vacio', async () => {
    const wrapper = montar({ sort: 'cliente', direction: 'asc' });
    await wrapper.find('button').trigger('click');

    await wrapper.find('.menu [data-value=""]').trigger('click');

    expect(wrapper.emitted('ordenar')).toEqual([['']]);
  });

  it('marca la opcion vigente solo si el orden es de ESTA columna', async () => {
    const propia = montar({ sort: 'cliente', direction: 'asc' });
    await propia.find('button').trigger('click');
    expect(
      propia.find('.menu [data-value="asc"]').attributes('data-selected')
    ).toBe('true');
    expect(propia.find('[data-icon="i-lucide-arrow-up"]').exists()).toBe(true);

    const otra = montar({ sort: 'motivo', direction: 'asc' });
    await otra.find('button').trigger('click');
    expect(otra.find('.menu [data-value=""]').attributes('data-selected')).toBe(
      'true'
    );
    expect(otra.find('[data-icon="i-lucide-chevrons-up-down"]').exists()).toBe(
      true
    );
  });
});
