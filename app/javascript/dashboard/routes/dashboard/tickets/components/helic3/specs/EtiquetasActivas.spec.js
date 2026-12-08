import { mount } from '@vue/test-utils';
import EtiquetasActivas from '../EtiquetasActivas.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const ETIQUETAS = [
  {
    clave: 'sin_responder',
    nombre: 'Estado de la PQR',
    valor: 'Sin responder',
  },
  { clave: 'canal', nombre: 'Canal', valor: 'WhatsApp, Manual' },
];

const montar = () =>
  mount(EtiquetasActivas, { props: { etiquetas: ETIQUETAS, total: 23 } });

describe('EtiquetasActivas.vue — filtros activos (BAN-09)', () => {
  it('muestra el total y una etiqueta por filtro con su valor', () => {
    const wrapper = montar();

    expect(wrapper.text()).toContain(
      'TICKETS.INBOX.ACTIVE_FILTERS.RESULTS {"n":23}'
    );
    expect(wrapper.text()).toContain('Estado de la PQR: Sin responder');
    expect(wrapper.text()).toContain('Canal: WhatsApp, Manual');
  });

  it('la ✕ de una etiqueta pide quitar ese filtro', async () => {
    const wrapper = montar();

    await wrapper.find('button[aria-label*="Canal"]').trigger('click');

    expect(wrapper.emitted('quitar')).toEqual([['canal']]);
  });

  it('«Limpiar todo» pide limpiar la bandeja', async () => {
    const wrapper = montar();

    await wrapper
      .findAll('button')
      .find(b => b.text() === 'TICKETS.INBOX.ACTIVE_FILTERS.CLEAR_ALL')
      .trigger('click');

    expect(wrapper.emitted('limpiarTodo')).toHaveLength(1);
  });
});
