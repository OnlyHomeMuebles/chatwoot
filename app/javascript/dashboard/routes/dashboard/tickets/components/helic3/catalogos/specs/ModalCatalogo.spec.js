import { flushPromises, mount } from '@vue/test-utils';
import { h, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Interruptor from '../../Interruptor.vue';
import ModalCatalogo from '../ModalCatalogo.vue';

const dispatch = vi.fn();
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: () => ref({ isSaving: false }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

// CIU-05: el selector de ciudad sale del catálogo DANE.
vi.mock('dashboard/api/tickets', () => ({
  default: {
    municipios: () =>
      Promise.resolve({
        data: {
          departamentos: [{ id: 1, nombre: 'Valle del Cauca' }],
          municipios: [{ id: 76, nombre: 'Cali', departamento_id: 1 }],
        },
      }),
  },
}));

// El Dialog real usa <dialog> y se teletransporta al body: basta abrir y cerrar.
const Dialog = {
  name: 'Dialog',
  props: { title: { type: String, default: '' } },
  emits: ['confirm'],
  setup(props, { slots, expose, emit }) {
    const abierto = ref(false);
    expose({
      open: () => {
        abierto.value = true;
      },
      close: () => {
        abierto.value = false;
      },
    });
    const enviar = e => {
      e.preventDefault();
      emit('confirm');
    };
    return () =>
      abierto.value
        ? h('form', { onSubmit: enviar }, [
            h('h3', props.title),
            slots.default(),
            slots.footer(),
          ])
        : null;
  },
};

const categorias = [
  { id: 1, nombre: 'Logística', activo: true },
  { id: 2, nombre: 'Vieja', activo: false },
  { id: 3, nombre: 'Otra inactiva', activo: false },
];
const procesos = [
  { codigo: 'visita_tecnica', nombre: 'Visita técnica', activo: true },
  { codigo: 'recoleccion', nombre: 'Recolección', activo: false },
];

const abrir = async (tipo, registro) => {
  const wrapper = mount(ModalCatalogo, {
    props: { tipo, categorias, procesos },
    global: { stubs: { Dialog } },
  });
  wrapper.vm.abrir(registro);
  await flushPromises();
  return wrapper;
};
const campo = (wrapper, nombre) => wrapper.find(`input[name="${nombre}"]`);
const botonGuardar = wrapper => wrapper.find('button[type="submit"]');
const enviar = async wrapper => {
  await wrapper.find('form').trigger('submit');
  await flushPromises();
};
const opciones = wrapper => wrapper.findAll('option').map(o => o.text());

describe('ModalCatalogo.vue (ADM-05)', () => {
  beforeEach(() => {
    dispatch.mockReset();
    dispatch.mockResolvedValue();
    useAlert.mockClear();
  });

  it('propone el código desde el nombre hasta que se escribe a mano', async () => {
    const wrapper = await abrir('tipos');
    await campo(wrapper, 'nombre').setValue('Petición  especial #2');
    expect(campo(wrapper, 'codigo').element.value).toBe('peticion_especial_2');

    await campo(wrapper, 'codigo').setValue('mi_codigo');
    await campo(wrapper, 'nombre').setValue('Otro nombre');
    expect(campo(wrapper, 'codigo').element.value).toBe('mi_codigo');
  });

  it('un código con caracteres no admitidos no deja crear', async () => {
    const wrapper = await abrir('tipos');
    await campo(wrapper, 'nombre').setValue('Tipo');
    await campo(wrapper, 'codigo').setValue('Con Espacios');
    expect(botonGuardar(wrapper).attributes('disabled')).toBeDefined();
  });

  it('crea un motivo de PQR solo con categoría', async () => {
    const wrapper = await abrir('motivos_pqr');
    await campo(wrapper, 'nombre').setValue('Demora');
    expect(botonGuardar(wrapper).attributes('disabled')).toBeDefined();
    expect(opciones(wrapper)).toContain('Logística');
    expect(opciones(wrapper)).not.toContain('Vieja');

    await wrapper.find('select').setValue(1);
    await enviar(wrapper);
    expect(dispatch).toHaveBeenCalledWith('pqrCatalogos/createCatalogo', {
      tipo: 'motivos_pqr',
      data: {
        nombre: 'Demora',
        codigo: 'demora',
        categoria_id: 1,
        abre_garantia: 'nunca',
        plazo_dias_habiles: null,
      },
    });
    expect(wrapper.find('form').exists()).toBe(false);
    expect(useAlert).toHaveBeenCalledWith('TICKETS.ADMIN.SAVED');
  });

  const motivo = {
    id: 9,
    nombre: 'Demora',
    codigo: 'demora',
    categoria_id: 2,
    abre_garantia: 'nunca',
    plazo_dias_habiles: 15,
  };

  it('al editar bloquea el código y envía solo lo que cambió', async () => {
    const wrapper = await abrir('motivos_pqr', motivo);
    expect(campo(wrapper, 'codigo').attributes('disabled')).toBeDefined();
    expect(wrapper.text()).toContain('TICKETS.ADMIN.FORM.CODE_LOCKED');

    await campo(wrapper, 'nombre').setValue('Demora en entrega');
    await campo(wrapper, 'plazo_dias_habiles').setValue('');
    await enviar(wrapper);
    expect(dispatch).toHaveBeenCalledWith('pqrCatalogos/updateCatalogo', {
      tipo: 'motivos_pqr',
      id: 9,
      data: { nombre: 'Demora en entrega', plazo_dias_habiles: null },
    });
  });

  it('guardar sin cambios cierra sin llamar al servidor', async () => {
    const wrapper = await abrir('motivos_pqr', motivo);
    await enviar(wrapper);
    expect(dispatch).not.toHaveBeenCalled();
    expect(wrapper.find('form').exists()).toBe(false);
  });

  it('la categoría actual aparece aunque esté inactiva', async () => {
    const wrapper = await abrir('motivos_pqr', motivo);
    expect(opciones(wrapper)).toContain('Vieja');
    expect(opciones(wrapper)).not.toContain('Otra inactiva');
  });

  it('un plazo con decimales no deja guardar', async () => {
    const wrapper = await abrir('motivos_pqr', motivo);
    await campo(wrapper, 'plazo_dias_habiles').setValue('2.5');
    expect(botonGuardar(wrapper).attributes('disabled')).toBeDefined();
  });

  it('si el servidor rechaza, queda abierto con lo escrito y la causa', async () => {
    dispatch.mockRejectedValue({
      response: { status: 422, data: { message: 'Codigo ya está en uso' } },
    });
    const wrapper = await abrir('tipos');
    await campo(wrapper, 'nombre').setValue('Queja');
    await enviar(wrapper);
    expect(wrapper.find('[role="alert"]').text()).toBe('Codigo ya está en uso');
    expect(campo(wrapper, 'nombre').element.value).toBe('Queja');
  });

  it('muestra el aviso de la SIC cuando Reporte SIC está apagado', async () => {
    const wrapper = await abrir('categorias');
    const aviso = 'TICKETS.ADMIN.GENERA_RADICADO_AVISO';
    expect(wrapper.text()).not.toContain(aviso); // nace encendido
    await wrapper.findComponent(Interruptor).trigger('click');
    expect(wrapper.text()).toContain(aviso);
  });

  // CIU-05: la cobertura se liga a una ciudad del catálogo DANE, elegida de ese
  // catálogo (ComboBox con búsqueda), no escrita a mano; se guarda su municipio_id.
  it('coberturas: el municipio se elige del catálogo DANE (CIU-05)', async () => {
    const wrapper = await abrir('coberturas_ciudad');
    const combo = wrapper.findComponent(ComboBox);
    expect(combo.props('options')).toEqual([
      { value: 76, label: 'Cali (Valle del Cauca)' },
    ]);
    await campo(wrapper, 'nombre').setValue('Cali');
    combo.vm.$emit('update:modelValue', 76);
    await wrapper.find('select').setValue('visita_tecnica');
    await enviar(wrapper);
    expect(dispatch.mock.calls[0][1].data).toEqual({
      nombre: 'Cali',
      codigo: 'cali',
      municipio_id: 76,
      tecnico_propio: false,
      origen_ruta: 'visita_tecnica',
    });
  });

  it('Inicio de ruta ofrece los procesos activos y conserva el guardado', async () => {
    const cobertura = { id: 5, nombre: 'Cali', codigo: 'cali' };
    const inicio = 'TICKETS.ADMIN.FORM.NO_PROCESS';
    const conInactivo = await abrir('coberturas_ciudad', {
      ...cobertura,
      origen_ruta: 'recoleccion',
    });
    expect(opciones(conInactivo)).toEqual([
      inicio,
      'Visita técnica',
      'Recolección',
    ]);
    const desconocido = await abrir('coberturas_ciudad', {
      ...cobertura,
      origen_ruta: 'mal_escrito',
    });
    expect(opciones(desconocido)).toEqual([
      inicio,
      'Visita técnica',
      'mal_escrito',
    ]);
    expect(desconocido.find('select').element.value).toBe('mal_escrito');
  });
});
