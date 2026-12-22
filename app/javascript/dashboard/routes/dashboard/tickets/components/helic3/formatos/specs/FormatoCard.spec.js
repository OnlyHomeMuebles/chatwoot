import { shallowMount } from '@vue/test-utils';
import FormatoCard from '../FormatoCard.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

// FMT-09: pega los parametros al texto para poder comprobarlos.
vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (clave, datos) =>
      datos ? `${clave}:${Object.values(datos).join()}` : clave,
  }),
}));

const formatoConActiva = {
  id: 1,
  codigo: 'visita_tecnica',
  nombre: 'Visita técnica',
  activa_id: 10,
  versiones: [
    { id: 10, version: 3, estado: 'activa', marcadores: ['CLIENTE'] },
  ],
};
const formatoSinActiva = {
  id: 2,
  codigo: 'recoleccion',
  nombre: 'Recolección',
  activa_id: null,
  versiones: [],
};

const montar = props =>
  shallowMount(FormatoCard, { props: { esAdmin: true, ...props } });

describe('FormatoCard', () => {
  it('muestra el nombre del formato', () => {
    expect(montar({ formato: formatoConActiva }).text()).toContain(
      'Visita técnica'
    );
  });

  it('un formato sin activa avisa que no tiene plantilla', () => {
    const wrapper = montar({ formato: formatoSinActiva });
    expect(wrapper.find('[data-testid="sin-plantilla"]').exists()).toBe(true);
  });

  it('un agente (no admin) no ve el boton de subir', () => {
    const wrapper = montar({ formato: formatoConActiva, esAdmin: false });
    expect(wrapper.find('[data-testid="btn-subir"]').exists()).toBe(false);
  });

  it('un admin si ve el boton de subir', () => {
    const wrapper = montar({ formato: formatoConActiva });
    expect(wrapper.find('[data-testid="btn-subir"]').exists()).toBe(true);
  });

  it('muestra los marcadores desconocidos del 422', () => {
    const wrapper = montar({
      formato: formatoConActiva,
      errores: ['CLEINTE'],
    });
    expect(wrapper.find('[data-testid="desconocidos"]').text()).toContain(
      'CLEINTE'
    );
  });

  it('un error que no es de marcadores sale sin el titulo de marcadores [FMT-10]', () => {
    const wrapper = montar({
      formato: formatoConActiva,
      errores: ['no se pudo leer el archivo'],
      motivo: 'ilegible',
    });
    const lista = wrapper.find('[data-testid="desconocidos"]');
    expect(lista.text()).toContain('no se pudo leer el archivo');
    expect(lista.text()).not.toContain('TICKETS.FORMATOS.DESCONOCIDOS');
  });

  it('el titulo de marcadores solo sale con motivo marcadores, no por defecto [FMT-10]', () => {
    const sinMotivo = montar({
      formato: formatoConActiva,
      errores: [
        'otra operacion modifico esta plantilla al mismo tiempo; reintenta',
      ],
    });
    expect(sinMotivo.find('[data-testid="desconocidos"]').text()).not.toContain(
      'TICKETS.FORMATOS.DESCONOCIDOS'
    );
    const conMotivo = montar({
      formato: formatoConActiva,
      errores: ['{{CLEINTE}} no existe'],
      motivo: 'marcadores',
    });
    expect(conMotivo.find('[data-testid="desconocidos"]').text()).toContain(
      'TICKETS.FORMATOS.DESCONOCIDOS'
    );
  });

  it('mientras sube, el boton muestra que trabaja y no se puede pulsar [FMT-10]', () => {
    const wrapper = montar({ formato: formatoConActiva, subiendo: true });
    const boton = wrapper
      .findAllComponents(Button)
      .find(b => b.attributes('data-testid') === 'btn-subir');
    expect(boton.props('isLoading')).toBe(true);
    expect(boton.attributes('disabled')).toBeDefined();
    expect(boton.props('label')).toBe('TICKETS.FORMATOS.SUBIENDO');
  });

  it('emite subir cuando el admin elige un archivo', async () => {
    const wrapper = montar({ formato: formatoConActiva });
    const input = wrapper.find('[data-testid="input-archivo"]');
    Object.defineProperty(input.element, 'files', {
      value: [new File(['x'], 'p.docx')],
      configurable: true,
    });
    await input.trigger('change');
    expect(wrapper.emitted('subir')).toBeTruthy();
    expect(wrapper.emitted('subir')[0][0].formato).toStrictEqual(
      formatoConActiva
    );
    expect(wrapper.emitted('subir')[0][0].archivo.name).toBe('p.docx');
  });

  it('un formato activo muestra desactivar y al confirmar emite su id [FMT-06]', () => {
    const close = vi.fn();
    const wrapper = shallowMount(FormatoCard, {
      props: { esAdmin: true, formato: { ...formatoConActiva, activo: true } },
      global: {
        stubs: {
          Dialog: {
            name: 'Dialog',
            props: ['title'],
            template: '<div />',
            methods: { open: vi.fn(), close },
          },
        },
      },
    });

    expect(wrapper.find('[data-testid="btn-desactivar"]').exists()).toBe(true);
    const dialogos = wrapper.findAllComponents({ name: 'Dialog' });
    dialogos
      .find(d => d.props('title') === 'TICKETS.FORMATOS.DESACTIVAR')
      .vm.$emit('confirm');
    expect(wrapper.emitted('desactivar')[0]).toEqual([1]);
    expect(close).toHaveBeenCalled();
  });

  it('un formato desactivado muestra badge y botón Reactivar, y emite su id [FMT-06]', () => {
    const wrapper = montar({ formato: { ...formatoConActiva, activo: false } });

    expect(wrapper.find('[data-testid="badge-desactivado"]').exists()).toBe(
      true
    );
    expect(wrapper.find('[data-testid="btn-desactivar"]').exists()).toBe(false);

    const reactivar = wrapper
      .findAllComponents(Button)
      .find(b => b.attributes('data-testid') === 'btn-reactivar');
    reactivar.vm.$emit('click');
    expect(wrapper.emitted('reactivar')[0]).toEqual([1]);
  });

  it('al confirmar, emite activar y CIERRA el dialogo', () => {
    const close = vi.fn();
    const formatoConBorrador = {
      id: 3,
      codigo: 'x',
      nombre: 'X',
      activa_id: null,
      versiones: [{ id: 20, version: 1, estado: 'borrador', marcadores: [] }],
    };
    const wrapper = shallowMount(FormatoCard, {
      props: { esAdmin: true, formato: formatoConBorrador },
      global: {
        stubs: {
          VersionesFormato: { template: '<div />', methods: { close() {} } },
          Dialog: {
            name: 'Dialog',
            template: '<div />',
            methods: { open: vi.fn(), close },
          },
        },
      },
    });
    wrapper
      .findAllComponents(Button)
      .find(b => b.attributes('data-testid') === 'btn-activar')
      .vm.$emit('click');
    wrapper.findComponent({ name: 'Dialog' }).vm.$emit('confirm');
    expect(wrapper.emitted('activar')[0]).toEqual([20]);
    expect(close).toHaveBeenCalled();
  });
});

describe('FormatoCard: versiones [FMT-13]', () => {
  const retirada = { id: 9, version: 2, estado: 'retirada', documentos: 4 };
  const activa = { id: 10, version: 3, estado: 'activa', documentos: 0 };
  const con = versiones => ({ ...formatoConActiva, versiones });
  const DialogStub = {
    name: 'Dialog',
    props: ['title', 'description'],
    template: '<div />',
    methods: { open: vi.fn(), close: vi.fn() },
  };
  const cerrarVentana = vi.fn();
  const VersionesStub = {
    name: 'VersionesFormato',
    template: '<div />',
    methods: { open: vi.fn(), close: cerrarVentana },
  };
  const montarCon = versiones =>
    shallowMount(FormatoCard, {
      props: { esAdmin: true, formato: con(versiones) },
      global: {
        stubs: { Dialog: DialogStub, VersionesFormato: VersionesStub },
      },
    });
  const volverA = async (wrapper, version) => {
    await wrapper
      .findComponent({ name: 'VersionesFormato' })
      .vm.$emit('activar', version);
    return wrapper
      .findAllComponents({ name: 'Dialog' })
      .find(d => d.props('title') === 'TICKETS.FORMATOS.ACTIVAR');
  };

  it('la ventana se ofrece solo cuando hay mas de una version', () => {
    const boton = '[data-testid="btn-versiones"]';
    expect(montarCon([activa]).find(boton).exists()).toBe(false);
    expect(montarCon([activa, retirada]).find(boton).exists()).toBe(true);
  });

  it.each([
    [0, 'TICKETS.FORMATOS.ACTIVAR_ELIMINA:2,3'],
    [5, 'TICKETS.FORMATOS.ACTIVAR_RETIRA:2,3,5'],
  ])(
    'si la activa genero %i documentos, la confirmación dice qué pasa con ella',
    async (documentos, aviso) => {
      const wrapper = montarCon([{ ...activa, documentos }, retirada]);
      const dialogo = await volverA(wrapper, retirada);
      expect(dialogo.props('description')).toBe(aviso);
      expect(wrapper.emitted('activar')).toBeUndefined();
    }
  );

  it('al confirmar activa la version elegida (no el borrador) y cierra la ventana', async () => {
    const borrador = { id: 11, version: 4, estado: 'borrador', documentos: 0 };
    const wrapper = montarCon([borrador, activa, retirada]);
    const dialogo = await volverA(wrapper, retirada);
    await dialogo.vm.$emit('confirm');
    expect(wrapper.emitted('activar')).toEqual([[9]]);
    expect(cerrarVentana).toHaveBeenCalled();
  });
});

describe('FormatoCard: eliminar [FMT-09]', () => {
  const desactivado = {
    ...formatoSinActiva,
    activo: false,
    de_fabrica: false,
    documentos_generados: 0,
    procesos_sugeridos: [],
  };
  const boton = wrapper => wrapper.find('[data-testid="btn-eliminar"]');
  const dialogo = wrapper =>
    wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('title') === 'TICKETS.FORMATOS.ELIMINAR');

  it('un formato activo no muestra Eliminar; uno desactivado sí', () => {
    const activo = { ...desactivado, activo: true };
    expect(boton(montar({ formato: activo })).exists()).toBe(false);
    expect(boton(montar({ formato: desactivado })).exists()).toBe(true);
  });

  it('un agente no ve Eliminar', () => {
    const wrapper = montar({ formato: desactivado, esAdmin: false });
    expect(boton(wrapper).exists()).toBe(false);
  });

  it('con documentos no ofrece Eliminar y dice cuántos', () => {
    const wrapper = montar({
      formato: { ...desactivado, documentos_generados: 3 },
    });
    expect(boton(wrapper).exists()).toBe(false);
    expect(wrapper.find('[data-testid="no-eliminable"]').text()).toBe(
      'TICKETS.FORMATOS.CON_DOCUMENTOS:3'
    );
  });

  // FMT-14: un formato de fabrica desactivado y sin uso SÍ se puede eliminar.
  it('un formato de fabrica sin uso sí ofrece Eliminar [FMT-14]', () => {
    const wrapper = montar({ formato: { ...desactivado, de_fabrica: true } });
    expect(boton(wrapper).exists()).toBe(true);
  });

  it('la confirmación avisa qué procesos quedan sin sugerencia', () => {
    const wrapper = montar({
      formato: { ...desactivado, procesos_sugeridos: ['Visita', 'Cambio'] },
    });
    expect(dialogo(wrapper).props('description')).toContain(
      'TICKETS.FORMATOS.ELIMINAR_PROCESOS:Visita, Cambio'
    );
  });

  // FMT-14: confirmacion estilo GitHub. El boton de confirmar queda bloqueado
  // hasta que el admin escriba el codigo EXACTO del formato. Se usa un stub de
  // Dialog que SÍ renderiza su slot (shallowMount no lo hace) para ver el input.
  const DialogConSlot = {
    name: 'Dialog',
    props: ['title', 'description', 'disableConfirmButton'],
    template: '<div><slot /></div>',
    methods: { open() {}, close() {} },
  };
  const montarGitHub = formato =>
    shallowMount(FormatoCard, {
      props: { esAdmin: true, formato },
      global: { stubs: { Dialog: DialogConSlot } },
    });
  const dialogoEliminar = wrapper =>
    wrapper
      .findAllComponents({ name: 'Dialog' })
      .find(d => d.props('title') === 'TICKETS.FORMATOS.ELIMINAR');
  const input = wrapper => wrapper.find('[data-testid="input-confirmacion"]');

  it('el botón de confirmar está bloqueado hasta escribir el código exacto [FMT-14]', async () => {
    const wrapper = montarGitHub(desactivado);

    expect(dialogoEliminar(wrapper).props('disableConfirmButton')).toBe(true);
    await input(wrapper).setValue('recoleccion');
    expect(dialogoEliminar(wrapper).props('disableConfirmButton')).toBe(false);
  });

  it('con el código mal escrito el botón sigue bloqueado [FMT-14]', async () => {
    const wrapper = montarGitHub(desactivado);

    await input(wrapper).setValue('recolección-mal');
    expect(dialogoEliminar(wrapper).props('disableConfirmButton')).toBe(true);
  });

  it('al confirmar emite eliminar con el id y la confirmación escrita [FMT-14]', async () => {
    const wrapper = montarGitHub(desactivado);

    await input(wrapper).setValue('recoleccion');
    await dialogoEliminar(wrapper).vm.$emit('confirm');

    expect(wrapper.emitted('eliminar')[0][0]).toEqual({
      id: 2,
      confirmacion: 'recoleccion',
    });
  });

  it('al reabrir el diálogo se limpia el código escrito antes [FMT-14]', async () => {
    const wrapper = montarGitHub(desactivado);

    await input(wrapper).setValue('recoleccion');
    expect(dialogoEliminar(wrapper).props('disableConfirmButton')).toBe(false);

    await boton(wrapper).trigger('click');

    expect(input(wrapper).element.value).toBe('');
    expect(dialogoEliminar(wrapper).props('disableConfirmButton')).toBe(true);
  });
});
