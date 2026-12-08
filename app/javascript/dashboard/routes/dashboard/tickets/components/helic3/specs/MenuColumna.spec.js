import { mount } from '@vue/test-utils';
import MenuColumna from '../MenuColumna.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const montar = (props = {}) =>
  mount(MenuColumna, {
    props: { label: 'Radicado', columna: 'radicado', ...props },
    slots: {
      default: `<template #default="{ cerrar }">
        <button class="filtro" @click="cerrar">Garantía</button>
      </template>`,
    },
    global: { directives: { onClickaway: {} } },
    attachTo: document.body,
  });

const cabecera = wrapper => wrapper.find('button[aria-expanded]');
const abrir = wrapper => cabecera(wrapper).trigger('click');
const panel = wrapper => wrapper.findComponent({ name: 'PanelFiltro' });
const opcionesOrden = wrapper =>
  panel(wrapper)
    .findComponent({ name: 'ListaOpciones' })
    .findAll('button')
    .map(b => b.text());

describe('MenuColumna.vue — menú propio de cada columna (BAN-10)', () => {
  it('cada columna nombra sus dos órdenes, sin «menor a mayor» genérico', async () => {
    const casos = {
      cliente: ['AZ', 'ZA'],
      radicado: ['NEWEST', 'OLDEST'],
      etapa: ['PROCESS', 'PROCESS_REVERSE'],
      vencimiento: ['DUE_FIRST', 'DUE_LAST'],
    };
    await Promise.all(
      Object.entries(casos).map(async ([columna, rotulos]) => {
        const wrapper = montar({ columna });
        await abrir(wrapper);
        expect(opcionesOrden(wrapper)).toEqual(
          rotulos.map(r => `TICKETS.INBOX.SORT.${r}`)
        );
        wrapper.unmount();
      })
    );
  });

  it('elegir un orden lo emite y cierra el menú', async () => {
    const wrapper = montar();
    await abrir(wrapper);

    await panel(wrapper).findAll('button')[0].trigger('click');

    expect(wrapper.emitted('ordenar')).toEqual([['desc']]);
    expect(panel(wrapper).exists()).toBe(false);
    wrapper.unmount();
  });

  it('«Quitar orden» va al pie, solo con un orden pedido, y vuelve al de por defecto', async () => {
    const quitar = wrapper =>
      panel(wrapper)
        .findAll('button')
        .find(b => b.text() === 'TICKETS.INBOX.SORT.CLEAR');
    const sinOrden = montar({ pista: 'Consecutivo' });
    await abrir(sinOrden);
    expect(quitar(sinOrden).attributes('disabled')).toBeDefined();
    expect(panel(sinOrden).text()).toContain('Consecutivo');
    sinOrden.unmount();

    const wrapper = montar({
      orden: { sort: 'radicado', direction: 'asc' },
      ordenado: true,
    });
    await abrir(wrapper);
    expect(opcionesOrden(wrapper)).toEqual([
      'TICKETS.INBOX.SORT.NEWEST',
      'TICKETS.INBOX.SORT.OLDEST',
    ]);
    await quitar(wrapper).trigger('click');

    expect(wrapper.emitted('ordenar')).toEqual([['']]);
    wrapper.unmount();
  });

  it('las columnas del proceso ordenan con flechas hacia adelante y atrás', async () => {
    const wrapper = montar({ columna: 'etapa' });
    await abrir(wrapper);

    const lista = panel(wrapper).findComponent({ name: 'ListaOpciones' });
    expect(lista.find('.i-lucide-arrow-right').exists()).toBe(true);
    expect(lista.find('.i-lucide-arrow-left').exists()).toBe(true);
    wrapper.unmount();
  });

  it('la cabecera del orden vigente se resalta con su flecha y el número de filtros', () => {
    const wrapper = montar({
      orden: { sort: 'radicado', direction: 'desc' },
      activos: 2,
    });

    expect(cabecera(wrapper).find('.i-lucide-arrow-down').exists()).toBe(true);
    expect(cabecera(wrapper).classes()).toContain('bg-n-blue-3');
    expect(cabecera(wrapper).text()).toBe('Radicado 2');
    wrapper.unmount();
  });

  it('sin orden ni filtros la cabecera muestra ⇅ y ningún número', () => {
    const wrapper = montar({ orden: { sort: 'cliente', direction: 'asc' } });

    expect(cabecera(wrapper).find('.i-lucide-arrow-up-down').exists()).toBe(
      true
    );
    expect(cabecera(wrapper).classes()).not.toContain('bg-n-blue-3');
    expect(cabecera(wrapper).text()).toBe('Radicado');
    wrapper.unmount();
  });

  it('el filtro de la columna va en el menú y puede cerrarlo', async () => {
    const wrapper = montar();
    await abrir(wrapper);

    await wrapper.find('.filtro').trigger('click');

    expect(panel(wrapper).exists()).toBe(false);
    wrapper.unmount();
  });

  it('Esc cierra el menú', async () => {
    const wrapper = montar();
    await abrir(wrapper);

    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    await wrapper.vm.$nextTick();

    expect(panel(wrapper).exists()).toBe(false);
    wrapper.unmount();
  });

  it('las columnas del borde derecho abren hacia la izquierda', async () => {
    const wrapper = montar({ alinearFinal: true });
    await abrir(wrapper);

    expect(panel(wrapper).classes()).toContain('end-0');
    wrapper.unmount();
  });
});
