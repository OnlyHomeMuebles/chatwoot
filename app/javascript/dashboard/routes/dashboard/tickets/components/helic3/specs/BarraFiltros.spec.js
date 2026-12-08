import { mount } from '@vue/test-utils';
import { reactive } from 'vue';
import BarraFiltros from '../BarraFiltros.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const op = (value, label, count = null) => ({ value, label, count });

const LISTAS = {
  categoria_id: [op(1, 'Garantía', 3)],
  tipo_id: [op(5, 'Reclamo')],
  motivo_pqr_id: [op(8, 'Producto defectuoso')],
  etapa_id: [op(4, 'En gestión')],
  garantia_estado: [
    op('en_proceso', 'En proceso'),
    op('finalizada', 'Finalizadas'),
    op('sin_garantia', 'Sin garantía'),
    op('con_garantia', 'Con garantía'),
  ],
  garantia_proceso_id: [op(3, 'Recolección', 1)],
  plazo: [op('vencida', 'Vencida', 2), op('en_plazo', 'En plazo', 1)],
  assignee_id: [op('sin_asignar', 'Sin asignar', 1), op(7, 'Ana', 2)],
  ciudad: [op('Bogotá', 'Bogotá', 2)],
};

const filtrosVacios = () =>
  reactive({
    categoria_id: '',
    tipo_id: '',
    motivo_pqr_id: '',
    etapa_id: '',
    garantia_estado: '',
    garantia_proceso_id: '',
    plazo: '',
    vencidas: false,
    radicada_desde: '',
    radicada_hasta: '',
    assignee_id: '',
    mine: false,
    ciudad: '',
  });

const montar = ({ filtros = filtrosVacios(), resumen = () => '' } = {}) =>
  mount(BarraFiltros, {
    props: { filtros, listas: LISTAS, resumen, conteoMios: 4 },
    global: { directives: { onClickaway: {} } },
  });

const chip = (wrapper, nombre) =>
  wrapper
    .findAllComponents({ name: 'FiltroChip' })
    .find(c => c.props('label') === `TICKETS.INBOX.FILTERS.${nombre}`);

const abrir = async (wrapper, nombre) => {
  await chip(wrapper, nombre).find('button').trigger('click');
  return chip(wrapper, nombre);
};

const opcion = (contenedor, texto) =>
  contenedor
    .findAll('button')
    .find(b => b.find('span').exists() && b.find('span').text() === texto);

describe('BarraFiltros.vue — barra agrupada de la bandeja (BAN-09)', () => {
  it('muestra los cuatro grupos con su rótulo y sus filtros', () => {
    const wrapper = montar();

    const grupos = wrapper.findAll('[role="group"]');
    expect(grupos.map(g => g.attributes('aria-label'))).toEqual([
      'TICKETS.INBOX.GROUPS.CASE',
      'TICKETS.INBOX.GROUPS.PROCESS',
      'TICKETS.INBOX.GROUPS.DEADLINE',
      'TICKETS.INBOX.GROUPS.PEOPLE',
    ]);
    expect(
      wrapper
        .findAllComponents({ name: 'FiltroChip' })
        .map(c => c.props('label'))
    ).toEqual([
      'TICKETS.INBOX.FILTERS.CATEGORY',
      'TICKETS.INBOX.FILTERS.TYPE',
      'TICKETS.INBOX.FILTERS.MOTIVE',
      'TICKETS.INBOX.FILTERS.STAGE',
      'TICKETS.INBOX.FILTERS.WARRANTY',
      'TICKETS.INBOX.FILTERS.DEADLINE',
      'TICKETS.INBOX.FILTERS.FILED_DATE',
      'TICKETS.INBOX.FILTERS.ASSIGNEE',
      'TICKETS.INBOX.FILTERS.CITY',
    ]);
  });

  it('elegir una opción emite el filtro y cierra el desplegable', async () => {
    const wrapper = montar();
    const categoria = await abrir(wrapper, 'CATEGORY');

    await opcion(categoria, 'Garantía').trigger('click');

    expect(wrapper.emitted('cambiar')).toEqual([[{ categoria_id: 1 }]]);
    expect(categoria.findComponent({ name: 'PanelFiltro' }).exists()).toBe(
      false
    );
  });

  it('el resumen del filtro va en el botón y su ✕ pide quitarlo', async () => {
    const wrapper = montar({
      resumen: clave => (clave === 'garantia' ? 'Recolección' : ''),
    });

    expect(chip(wrapper, 'WARRANTY').props('resumen')).toBe('Recolección');
    chip(wrapper, 'WARRANTY').vm.$emit('limpiar');

    expect(wrapper.emitted('quitar')).toEqual([['garantia']]);
  });

  it('Responsable: «Asignados a mí» usa mine y un agente lo quita', async () => {
    const wrapper = montar();
    let responsable = await abrir(wrapper, 'ASSIGNEE');
    expect(opcion(responsable, 'TICKETS.INBOX.FILTERS.MINE').text()).toContain(
      '4'
    );

    await opcion(responsable, 'TICKETS.INBOX.FILTERS.MINE').trigger('click');
    responsable = await abrir(wrapper, 'ASSIGNEE');
    await opcion(responsable, 'Ana').trigger('click');

    expect(wrapper.emitted('cambiar')).toEqual([
      [{ mine: true, assignee_id: '' }],
      [{ mine: false, assignee_id: 7 }],
    ]);
  });

  it('Garantía: «Sin garantía» quita el proceso y un proceso quita «Sin garantía»', async () => {
    const filtros = filtrosVacios();
    filtros.garantia_estado = 'sin_garantia';
    const wrapper = montar({ filtros });
    const garantia = await abrir(wrapper, 'WARRANTY');

    expect(opcion(garantia, 'Con garantía')).toBeUndefined();
    await opcion(garantia, 'Sin garantía').trigger('click');
    await opcion(garantia, 'Recolección').trigger('click');

    expect(wrapper.emitted('cambiar')).toEqual([
      [{ garantia_estado: 'sin_garantia', garantia_proceso_id: '' }],
      [{ garantia_proceso_id: 3, garantia_estado: '' }],
    ]);
  });

  it('Vencimiento reemplaza el alias viejo vencidas', async () => {
    const filtros = filtrosVacios();
    filtros.vencidas = true;
    const wrapper = montar({ filtros });
    const vencimiento = await abrir(wrapper, 'DEADLINE');

    expect(opcion(vencimiento, 'Vencida').attributes('aria-pressed')).toBe(
      'true'
    );
    await opcion(vencimiento, 'En plazo').trigger('click');

    expect(wrapper.emitted('cambiar')).toEqual([
      [{ plazo: 'en_plazo', vencidas: false }],
    ]);
  });

  describe('Fecha de radicación', () => {
    beforeEach(() => {
      vi.useFakeTimers({ toFake: ['Date'] });
      vi.setSystemTime(new Date(2026, 2, 15, 10));
    });
    afterEach(() => vi.useRealTimers());

    it('los atajos llenan el rango', async () => {
      const wrapper = montar();
      let fecha = await abrir(wrapper, 'FILED_DATE');
      await opcion(fecha, 'TICKETS.INBOX.DATES.LAST_MONTH').trigger('click');
      fecha = await abrir(wrapper, 'FILED_DATE');
      await opcion(fecha, 'TICKETS.INBOX.DATES.LAST_7_DAYS').trigger('click');

      expect(wrapper.emitted('cambiar')).toEqual([
        [{ radicada_desde: '2026-02-01', radicada_hasta: '2026-02-28' }],
        [{ radicada_desde: '2026-03-09', radicada_hasta: '2026-03-15' }],
      ]);
    });

    it('marca el atajo que coincide y acepta un rango propio', async () => {
      const filtros = filtrosVacios();
      filtros.radicada_desde = '2026-03-01';
      filtros.radicada_hasta = '2026-03-15';
      const wrapper = montar({ filtros });
      const fecha = await abrir(wrapper, 'FILED_DATE');

      expect(
        opcion(fecha, 'TICKETS.INBOX.DATES.THIS_MONTH').attributes(
          'aria-pressed'
        )
      ).toBe('true');
      await fecha.findAll('input[type="date"]')[0].setValue('2026-01-10');
      await fecha.findAll('input[type="date"]')[0].trigger('change');

      expect(wrapper.emitted('cambiar').at(-1)).toEqual([
        { radicada_desde: '2026-01-10' },
      ]);
    });
  });
});
