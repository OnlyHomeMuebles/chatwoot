import { reactive, ref } from 'vue';
import { atajosFecha, useRotulosFiltros } from '../useRotulosFiltros';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
    locale: { value: 'es' },
  }),
}));

const filtrosVacios = () =>
  reactive({
    categoria_id: '',
    tipo_id: '',
    motivo_pqr_id: '',
    detalle_tipificado_id: '',
    etapa_id: '',
    garantia_estado: '',
    garantia_proceso_id: '',
    plazo: '',
    vence_desde: '',
    vence_hasta: '',
    radicada_desde: '',
    radicada_hasta: '',
    assignee_id: '',
    mine: false,
    ciudad: '',
    centro_operacion: '',
    canal: [],
    creado_por: [],
    compra_desde: '',
    compra_hasta: '',
    amparo: '',
    factura: '',
    producto: '',
    q: '',
    vencidas: false,
    sin_responder: false,
  });

const CATALOGOS = {
  tipos: [{ id: 5, nombre: 'Reclamo' }],
  motivos_pqr: [
    { id: 8, nombre: 'Producto', categoria: { id: 1, nombre: 'Garantía' } },
    { id: 9, nombre: 'Entrega', categoria: { id: 1, nombre: 'Garantía' } },
  ],
  etapas_pqr: [{ id: 4, nombre: 'En gestión' }],
  procesos_garantia: [{ id: 3, nombre: 'Recolección' }],
};

const montar = ({
  filtros = filtrosVacios(),
  opciones = {},
  umbralAmarillo,
} = {}) =>
  useRotulosFiltros({
    filtros,
    opciones: ref(opciones),
    catalogos: ref(CATALOGOS),
    agentes: ref([{ id: 7, name: 'Ana' }]),
    usuarioId: ref(7),
    ...(umbralAmarillo === undefined
      ? {}
      : { umbralAmarillo: ref(umbralAmarillo) }),
  });

describe('useRotulosFiltros — rótulos y etiquetas de los filtros (BAN-09)', () => {
  it('sin las opciones de BAN-07 usa los catálogos y los agentes, sin conteo', () => {
    const { listas, conteoMios } = montar();

    expect(listas.value.categoria_id).toEqual([
      { value: 1, label: 'Garantía', count: null },
    ]);
    expect(listas.value.assignee_id).toEqual([
      {
        value: 'sin_asignar',
        label: 'TICKETS.INBOX.FILTERS.UNASSIGNED',
        count: null,
      },
      { value: 7, label: 'Ana', count: null },
    ]);
    expect(listas.value.plazo[0]).toEqual({
      value: 'vencida',
      label: 'TICKETS.INBOX.DEADLINE.VENCIDA',
      count: null,
    });
    expect(conteoMios.value).toBeNull();
  });

  it('con las opciones de BAN-07 usa sus valores y conteos', () => {
    const { listas, conteoMios } = montar({
      opciones: {
        plazo: [{ value: 'en_plazo', label: null, count: 2 }],
        assignee_id: [
          { value: 'sin_asignar', label: null, count: 1 },
          { value: 7, label: 'Ana', count: 3 },
        ],
      },
    });

    expect(listas.value.plazo).toEqual([
      { value: 'en_plazo', label: 'TICKETS.INBOX.DEADLINE.EN_PLAZO', count: 2 },
    ]);
    expect(conteoMios.value).toBe(3);
  });

  it('una etiqueta por filtro activo, incluidos los de pestañas y panel', () => {
    const filtros = filtrosVacios();
    Object.assign(filtros, {
      sin_responder: true,
      motivo_pqr_id: '8',
      garantia_estado: 'en_proceso',
      mine: true,
      ciudad: 'Bogotá',
      canal: ['whatsapp', 'manual'],
      factura: 'FV-1',
    });
    const { etiquetas } = montar({ filtros });

    expect(etiquetas.value.map(e => [e.clave, e.valor])).toEqual([
      ['sin_responder', 'TICKETS.INBOX.TABS.UNANSWERED'],
      ['motivo_pqr_id', 'Producto'],
      ['garantia_estado', 'TICKETS.INBOX.WARRANTY_STATE_FILTER.EN_PROCESO'],
      ['assignee_id', 'TICKETS.INBOX.FILTERS.MINE'],
      ['ciudad', 'Bogotá'],
      ['canal', 'TICKETS.INBOX.CHANNEL.WHATSAPP, TICKETS.INBOX.CHANNEL.MANUAL'],
      ['factura', 'FV-1'],
    ]);
    expect(etiquetas.value[0].nombre).toBe('TICKETS.INBOX.TABS.LABEL');
  });

  it('el rango de fechas se nombra por su atajo o por sus extremos', () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    vi.setSystemTime(new Date(2026, 2, 15, 10));
    const filtros = filtrosVacios();
    const { resumen } = montar({ filtros });

    filtros.radicada_desde = '2026-03-01';
    filtros.radicada_hasta = '2026-03-15';
    expect(resumen('radicada')).toBe('TICKETS.INBOX.DATES.THIS_MONTH');

    filtros.radicada_hasta = '';
    expect(resumen('radicada')).toMatch(/^TICKETS\.INBOX\.DATES\.FROM_DATE /);
    vi.useRealTimers();
  });

  it('un rango al revés se nombra al derecho y en el idioma de la cuenta (BAN-12)', () => {
    const filtros = filtrosVacios();
    Object.assign(filtros, {
      vence_desde: '2026-12-15',
      vence_hasta: '2026-11-30',
    });
    const { resumen } = montar({ filtros });

    // Algunos motores escriben «nov.» con punto: se compara sin él.
    expect(resumen('plazo').replace(/\./g, '')).toBe('30 nov – 15 dic');
  });

  it('el alias vencidas se ve como Vencimiento: Vencida', () => {
    const filtros = filtrosVacios();
    filtros.vencidas = true;
    const { etiquetas } = montar({ filtros });

    expect(etiquetas.value).toEqual([
      {
        clave: 'plazo',
        nombre: 'TICKETS.INBOX.FILTERS.DEADLINE',
        valor: 'TICKETS.INBOX.DEADLINE.VENCIDA',
      },
    ]);
  });

  it('quitar limpia todos los parámetros del filtro', () => {
    const filtros = filtrosVacios();
    Object.assign(filtros, {
      mine: true,
      vencidas: true,
      plazo: 'vencida',
      vence_desde: '2026-12-10',
      compra_desde: '2026-01-01',
      compra_hasta: '2026-02-01',
      canal: ['manual'],
      garantia_estado: 'en_proceso',
      garantia_proceso_id: '3',
    });
    const { quitar } = montar({ filtros });

    ['assignee_id', 'plazo', 'compra', 'canal', 'garantia'].forEach(quitar);

    expect(filtros).toEqual(filtrosVacios());
  });

  it('«Vence pronto» dice hasta cuántos días hábiles con el umbral de la cuenta', () => {
    const rotuloPronto = umbralAmarillo =>
      montar({ umbralAmarillo }).listas.value.plazo.find(
        op => op.value === 'vence_pronto'
      ).label;

    expect(rotuloPronto(3)).toBe(
      'TICKETS.INBOX.DEADLINE.VENCE_PRONTO_DAYS {"n":3}'
    );
    expect(rotuloPronto(null)).toBe('TICKETS.INBOX.DEADLINE.VENCE_PRONTO');
    expect(rotuloPronto(undefined)).toBe('TICKETS.INBOX.DEADLINE.VENCE_PRONTO');
  });

  it('Vencimiento resume el estado del plazo y «Vence entre» juntos', () => {
    const filtros = filtrosVacios();
    Object.assign(filtros, { plazo: 'en_plazo', vence_desde: '2026-12-10' });
    const { resumen, activos, etiquetas } = montar({ filtros });

    expect(resumen('plazo')).toMatch(
      /^TICKETS\.INBOX\.DEADLINE\.EN_PLAZO · TICKETS\.INBOX\.DATES\.FROM_DATE /
    );
    expect(activos('plazo')).toBe(2);
    expect(etiquetas.value.map(e => e.clave)).toEqual(['plazo']);

    filtros.plazo = '';
    expect(resumen('plazo')).toMatch(/^TICKETS\.INBOX\.DATES\.FROM_DATE /);
  });

  it('activos cuenta los parámetros encendidos de cada filtro', () => {
    const filtros = filtrosVacios();
    Object.assign(filtros, {
      garantia_estado: 'en_proceso',
      garantia_proceso_id: '3',
      mine: true,
    });
    const { activos } = montar({ filtros });

    expect(activos('garantia')).toBe(2);
    expect(activos('assignee_id')).toBe(1);
    expect(activos('q')).toBe(0);
  });

  it('atajosFecha calcula hoy, 7 días, este mes y el mes anterior', () => {
    expect(atajosFecha(new Date(2026, 0, 3))).toEqual([
      { clave: 'TODAY', desde: '2026-01-03', hasta: '2026-01-03' },
      { clave: 'LAST_7_DAYS', desde: '2025-12-28', hasta: '2026-01-03' },
      { clave: 'THIS_MONTH', desde: '2026-01-01', hasta: '2026-01-03' },
      { clave: 'LAST_MONTH', desde: '2025-12-01', hasta: '2025-12-31' },
    ]);
  });
});
