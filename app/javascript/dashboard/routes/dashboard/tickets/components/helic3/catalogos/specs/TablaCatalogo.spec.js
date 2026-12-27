import { mount } from '@vue/test-utils';
import TablaCatalogo from '../TablaCatalogo.vue';
import Interruptor from '../../Interruptor.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const categorias = [
  {
    id: 1,
    nombre: 'Logística',
    codigo: 'logistica',
    activo: true,
    genera_radicado: true,
  },
  {
    id: 2,
    nombre: 'Información',
    codigo: 'informacion',
    activo: false,
    genera_radicado: false,
  },
];

const montar = props =>
  mount(TablaCatalogo, {
    props: {
      tipo: 'categorias',
      registros: categorias,
      editable: true,
      ...props,
    },
    global: { directives: { tooltip: () => {} } },
  });

const encabezados = wrapper =>
  wrapper.findAll('th').map(th => th.text().replace('TICKETS.ADMIN.', ''));
const filas = wrapper => wrapper.findAll('tbody tr');
const celda = (wrapper, fila, columna) =>
  filas(wrapper)[fila].findAll('td')[columna].findAll('span')[1].text();
const accion = (wrapper, fila, nombre) =>
  filas(wrapper)[fila].find(`button[aria-label="TICKETS.ADMIN.${nombre}"]`);

describe('TablaCatalogo.vue (ADM-05)', () => {
  it.each([
    ['categorias', ['GENERA_RADICADO']],
    ['tipos', ['PLAZO_DIAS_HABILES', 'DERECHO_PETICION']],
    ['motivos_pqr', ['CATEGORIA_ID', 'ABRE_GARANTIA', 'PLAZO_DIAS_HABILES']],
    [
      'resultados',
      ['CIERRA_PQR', 'ABRE_GARANTIA', 'APROBACION_HUMANA', 'REQUIERE_ADMIN'],
    ],
    ['etapas_pqr', ['DETIENE_RELOJ', 'VISIBLE_CLIENTE']],
    ['detalles_tipificados', []],
    ['motivos_garantia', ['REGLA', 'PARAMETRO_DIAS']],
    ['procesos_garantia', ['ES_TERMINAL', 'PLAZO_DIAS_HABILES']],
    ['motivos_devolucion', []],
    ['coberturas_ciudad', ['TECNICO_PROPIO', 'ORIGEN_RUTA']],
  ])('%s muestra sus columnas propias', (tipo, propias) => {
    const wrapper = montar({ tipo, registros: [] });
    expect(encabezados(wrapper)).toEqual([
      `RECORD.${tipo.toUpperCase()}.NAME`,
      'COLUMNS.CODIGO',
      ...propias.map(c => `COLUMNS.${c}`),
      'COLUMNS.ESTADO',
      'COLUMNS.ACCIONES',
    ]);
  });

  it('busca por nombre o código sin distinguir tildes ni mayúsculas', async () => {
    const wrapper = montar();
    await wrapper.find('input[type="search"]').setValue('LOGISTICA');
    expect(filas(wrapper)).toHaveLength(1);
    expect(filas(wrapper)[0].text()).toContain('Logística');

    await wrapper.find('input[type="search"]').setValue('zzz');
    expect(filas(wrapper)).toHaveLength(0);
    expect(wrapper.text()).toContain('TICKETS.ADMIN.TABLE.NO_RESULTS');
  });

  it('filtra por estado y el pie cuenta los visibles', async () => {
    const wrapper = montar();
    await wrapper.find('select').setValue('inactivos');
    expect(filas(wrapper)).toHaveLength(1);
    expect(filas(wrapper)[0].text()).toContain('Información');
    expect(wrapper.text()).toContain('{"visibles":1,"total":2}');
  });

  it('la búsqueda sobrevive a la recarga de los registros', async () => {
    const wrapper = montar();
    await wrapper.find('input[type="search"]').setValue('logistica');
    await wrapper.setProps({ registros: categorias.map(c => ({ ...c })) });
    expect(filas(wrapper)).toHaveLength(1);
  });

  it('el estado concuerda con el género del catálogo', () => {
    expect(celda(montar(), 0, 3)).toBe('TICKETS.ADMIN.ACTIVE');
    expect(celda(montar(), 1, 3)).toBe('TICKETS.ADMIN.INACTIVE');
    const tipos = montar({ tipo: 'tipos' });
    expect(celda(tipos, 0, 4)).toBe('TICKETS.ADMIN.ACTIVE_M');
  });

  it('muestra la categoría, los plazos y los vacíos de un motivo', () => {
    const base = { nombre: 'A', codigo: 'a', activo: true };
    const wrapper = montar({
      tipo: 'motivos_pqr',
      categorias,
      registros: [
        {
          ...base,
          id: 1,
          categoria_id: 2,
          abre_garantia: 'segun_analisis',
          plazo_dias_habiles: 15,
        },
        {
          ...base,
          id: 2,
          categoria_id: 1,
          abre_garantia: 'nunca',
          plazo_dias_habiles: null,
        },
      ],
    });
    expect(celda(wrapper, 0, 2)).toBe('Información'); // aunque este inactiva
    expect(celda(wrapper, 0, 3)).toBe('TICKETS.ADMIN.ENUM.SEGUN_ANALISIS');
    expect(celda(wrapper, 0, 4)).toBe('TICKETS.ADMIN.TABLE.DAYS {"n":15}');
    expect(celda(wrapper, 1, 4)).toBe('—');
  });

  it('Inicio de ruta muestra el nombre del proceso, o el código si no existe', () => {
    const base = { nombre: 'Cali', activo: true, tecnico_propio: true };
    const wrapper = montar({
      tipo: 'coberturas_ciudad',
      procesos: [{ codigo: 'visita_tecnica', nombre: 'Visita técnica' }],
      registros: [
        { ...base, id: 1, codigo: 'a', origen_ruta: 'visita_tecnica' },
        { ...base, id: 2, codigo: 'b', origen_ruta: 'mal_escrito' },
      ],
    });
    expect(celda(wrapper, 0, 3)).toBe('Visita técnica');
    expect(celda(wrapper, 1, 3)).toBe('mal_escrito');
  });

  it('emite las acciones de la fila con su registro', async () => {
    const wrapper = montar();
    await wrapper.find('[data-testid="btn-crear"]').trigger('click');
    await accion(wrapper, 0, 'EDIT').trigger('click');
    await accion(wrapper, 0, 'DEACTIVATE').trigger('click');
    await accion(wrapper, 1, 'ACTIVATE').trigger('click');
    await accion(wrapper, 1, 'DELETE_CONFIRM').trigger('click');
    await wrapper.findComponent(Interruptor).trigger('click');
    expect(wrapper.emitted('crear')).toHaveLength(1);
    expect(wrapper.emitted('editar')).toEqual([[categorias[0]]]);
    expect(wrapper.emitted('alternarActivo')).toEqual([
      [categorias[0]],
      [categorias[1]],
    ]);
    expect(wrapper.emitted('borrar')).toEqual([[categorias[1]]]);
    expect(wrapper.emitted('alternarSic')).toEqual([[categorias[0]]]);
  });

  it('en solo lectura no hay crear ni acciones y el interruptor no responde', async () => {
    const wrapper = montar({ editable: false });
    expect(wrapper.find('[data-testid="btn-crear"]').exists()).toBe(false);
    expect(encabezados(wrapper)).not.toContain('COLUMNS.ACCIONES');
    expect(wrapper.find('button[aria-label]:not([role])').exists()).toBe(false);
    const interruptor = wrapper.findComponent(Interruptor);
    expect(interruptor.attributes('disabled')).toBeDefined();
    await interruptor.trigger('click');
    expect(wrapper.emitted('alternarSic')).toBeUndefined();
  });
});
