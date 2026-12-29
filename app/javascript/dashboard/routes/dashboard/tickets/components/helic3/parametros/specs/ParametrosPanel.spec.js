import { flushPromises, mount } from '@vue/test-utils';
import { defineComponent, h, ref } from 'vue';
import { onBeforeRouteLeave } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import Interruptor from '../../Interruptor.vue';
import ParametrosPanel from '../ParametrosPanel.vue';
import { useEdicionParametros } from '../useEdicionParametros';

const dispatch = vi.fn();
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-router', () => ({ onBeforeRouteLeave: vi.fn() }));
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args?.n ? `${key} ${args.n}` : key),
  }),
}));

const P = 'TICKETS.ADMIN.PARAMS';
const sembrar = () => [
  {
    id: 1,
    clave: 'amparo_garantia',
    valor: '12',
    unidad: 'meses',
    etiqueta: 'Amparo de garantía',
    descripcion: 'Tiempo de cobertura del producto.',
  },
  {
    id: 2,
    clave: 'agentes_desde_bd',
    valor: 'false',
    unidad: 'booleano',
    etiqueta: 'Agentes desde la base de datos',
    descripcion: 'Usa la configuración guardada.',
  },
  {
    id: 3,
    clave: 'mensaje_bienvenida',
    valor: 'Hola',
    unidad: 'texto',
    etiqueta: 'Bienvenida',
    descripcion: 'Saludo inicial del agente.',
  },
  {
    id: 4,
    clave: 'umbral_verde_pqr',
    valor: '8',
    unidad: 'dias_habiles',
    etiqueta: 'PQR en verde',
    descripcion: 'Días restantes para el verde.',
  },
  {
    id: 5,
    clave: 'autonomia_radicar_pqr',
    valor: 'otra cosa',
    unidad: 'texto',
    etiqueta: 'Autonomía para radicar PQR',
    descripcion: 'El agente propone o ejecuta.',
  },
];

// El panel con su edicion, como lo monta la pagina.
const parametros = ref([]);
const montar = ({ editable = true } = {}) => {
  const Pagina = defineComponent({
    setup() {
      const { ediciones, causas, editar, cancelar, guardar } =
        useEdicionParametros();
      return () =>
        h(ParametrosPanel, {
          parametros: parametros.value,
          ediciones,
          causas,
          editable,
          onEditar: editar,
          onCancelar: cancelar,
          onGuardar: guardar,
        });
    },
  });
  return mount(Pagina, { global: { directives: { tooltip: () => {} } } });
};

const fila = (wrapper, clave) => wrapper.find(`[data-clave="${clave}"]`);
const claves = wrapper =>
  wrapper.findAll('[data-clave]').map(f => f.attributes('data-clave'));
const campo = (wrapper, clave) =>
  fila(wrapper, clave).find('input, textarea, select');
const boton = (wrapper, nombre) =>
  wrapper.find(`[data-testid="btn-${nombre}"]`);
const deshabilitado = b => b.attributes('disabled') !== undefined;
const barra = wrapper => wrapper.find('[aria-live]').text();
const guardar = async wrapper => {
  await boton(wrapper, 'guardar').trigger('click');
  await flushPromises();
};
const editarTres = async wrapper => {
  await campo(wrapper, 'amparo_garantia').setValue('24');
  await wrapper.findComponent(Interruptor).trigger('click');
  await campo(wrapper, 'mensaje_bienvenida').setValue('Hola 💙\nBienvenida');
};

describe('ParametrosPanel.vue (ADM-06)', () => {
  beforeEach(() => {
    parametros.value = sembrar();
    dispatch.mockReset();
    dispatch.mockResolvedValue([]);
    useAlert.mockClear();
  });

  it('muestra nombre, explicación y unidad legible, no la clave', () => {
    const texto = fila(montar(), 'umbral_verde_pqr').text();
    expect(texto).toContain('PQR en verde');
    expect(texto).toContain('Días restantes para el verde.');
    expect(texto).toContain(`${P}.UNITS.DIAS_HABILES`);
    expect(texto).not.toContain('umbral_verde_pqr');
  });

  it('busca sin tildes por explicación, nombre, clave o grupo', async () => {
    const wrapper = montar();
    const buscar = async texto => {
      await wrapper.find('input[type="search"]').setValue(texto);
      return claves(wrapper);
    };
    expect(await buscar('dias restantes')).toEqual(['umbral_verde_pqr']);
    expect(await buscar('AUTONOMIA PARA')).toEqual(['autonomia_radicar_pqr']);
    expect(await buscar('agentes_desde')).toEqual(['agentes_desde_bd']);
    expect(await buscar('groups.autonomia')).toEqual([
      'autonomia_radicar_pqr',
      'agentes_desde_bd',
    ]);
    expect(await buscar('zzz')).toEqual([]);
    expect(wrapper.text()).toContain('TICKETS.ADMIN.TABLE.NO_RESULTS');
  });

  it('un grupo se pliega, y al buscar se ve lo que contiene', async () => {
    const wrapper = montar();
    await wrapper.find('button[aria-expanded]').trigger('click');
    expect(fila(wrapper, 'amparo_garantia').exists()).toBe(false);
    await wrapper.find('input[type="search"]').setValue('amparo');
    expect(fila(wrapper, 'amparo_garantia').exists()).toBe(true);
  });

  it('cuenta lo pendiente y volver al valor guardado lo descuenta', async () => {
    const wrapper = montar();
    expect(barra(wrapper)).toBe(`${P}.NO_CHANGES`);
    expect(deshabilitado(boton(wrapper, 'guardar'))).toBe(true);
    expect(deshabilitado(boton(wrapper, 'cancelar'))).toBe(true);

    await editarTres(wrapper);
    expect(barra(wrapper)).toBe(`${P}.UNSAVED 3`);
    expect(deshabilitado(boton(wrapper, 'guardar'))).toBe(false);

    await campo(wrapper, 'amparo_garantia').setValue('12');
    expect(barra(wrapper)).toBe(`${P}.UNSAVED 2`);
  });

  it('Cancelar devuelve los valores guardados', async () => {
    const wrapper = montar();
    await editarTres(wrapper);
    await boton(wrapper, 'cancelar').trigger('click');
    expect(campo(wrapper, 'amparo_garantia').element.value).toBe('12');
    expect(campo(wrapper, 'mensaje_bienvenida').element.value).toBe('Hola');
    expect(wrapper.findComponent(Interruptor).props('modelValue')).toBe(false);
    expect(barra(wrapper)).toBe(`${P}.NO_CHANGES`);
  });

  it.each([
    ['', 'VACIO'],
    ['2.5', 'ENTERO'],
  ])('«%s» en un número no deja guardar y lo indica', async (valor, motivo) => {
    const wrapper = montar();
    await campo(wrapper, 'umbral_verde_pqr').setValue(valor);
    expect(deshabilitado(boton(wrapper, 'guardar'))).toBe(true);
    expect(
      fila(wrapper, 'umbral_verde_pqr').find('[role="alert"]').text()
    ).toBe(`${P}.INVALID.${motivo}`);
  });

  it('envía juntos solo los que cambiaron, como texto', async () => {
    const wrapper = montar();
    await editarTres(wrapper);
    await guardar(wrapper);
    expect(dispatch.mock.calls).toEqual([
      [
        'pqrCatalogos/updateParametros',
        [
          { id: 1, valor: '24' },
          { id: 2, valor: 'true' },
          { id: 3, valor: 'Hola 💙\nBienvenida' },
        ],
      ],
    ]);
    expect(barra(wrapper)).toBe(`${P}.NO_CHANGES`);
    expect(useAlert).toHaveBeenCalledWith('TICKETS.ADMIN.SAVED');
  });

  it('si uno falla, sigue pendiente con lo escrito y su causa', async () => {
    dispatch.mockImplementation(async () => {
      parametros.value = sembrar().map(p =>
        p.id === 1 ? { ...p, valor: '24' } : p
      );
      const response = { status: 422, data: { message: 'Valor rechazado' } };
      return [{ id: 3, error: { response } }];
    });
    const wrapper = montar();
    await campo(wrapper, 'amparo_garantia').setValue('24');
    await campo(wrapper, 'mensaje_bienvenida').setValue('Nuevo');
    await guardar(wrapper);

    expect(campo(wrapper, 'amparo_garantia').element.value).toBe('24');
    expect(campo(wrapper, 'mensaje_bienvenida').element.value).toBe('Nuevo');
    expect(fila(wrapper, 'mensaje_bienvenida').text()).toContain(
      'Valor rechazado'
    );
    expect(barra(wrapper)).toBe(`${P}.UNSAVED 1`);
    expect(useAlert).toHaveBeenCalledWith(`${P}.PARTIAL 1`);
  });

  it('un valor de autonomía desconocido se muestra como Propone', async () => {
    const wrapper = montar();
    const selector = campo(wrapper, 'autonomia_radicar_pqr');
    expect(selector.element.value).toBe('propone');
    await selector.setValue('ejecuta');
    await guardar(wrapper);
    expect(dispatch.mock.calls[0][1]).toEqual([{ id: 5, valor: 'ejecuta' }]);
  });

  it('el agente ve todo en solo lectura y sin barra', () => {
    const wrapper = montar({ editable: false });
    expect(boton(wrapper, 'guardar').exists()).toBe(false);
    const controles = wrapper.findAll(
      '[data-clave] :is(input, textarea, select, [role="switch"])'
    );
    expect(controles).toHaveLength(5);
    expect(controles.every(deshabilitado)).toBe(true);
  });

  it('al salir con cambios sin guardar pide confirmación', async () => {
    const confirmar = vi.spyOn(window, 'confirm').mockReturnValue(false);
    const wrapper = montar();
    const alSalir = onBeforeRouteLeave.mock.lastCall[0];
    expect(alSalir()).toBe(true);
    expect(confirmar).not.toHaveBeenCalled();

    await campo(wrapper, 'amparo_garantia').setValue('24');
    expect(alSalir()).toBe(false);
    expect(confirmar).toHaveBeenCalledWith(`${P}.LEAVE_CONFIRM`);
  });
});
