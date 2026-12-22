import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import FormatosPanel from '../FormatosPanel.vue';
import FormatoCard from '../FormatoCard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

const formatosRef = ref([
  {
    id: 1,
    codigo: 'visita_tecnica',
    nombre: 'Visita',
    activo: true,
    activa_id: 10,
    versiones: [
      { id: 10, version: 1, estado: 'activa', marcadores: ['CLIENTE'] },
    ],
  },
]);
const marcadoresRef = ref({
  CLIENTE: { descripcion: 'Nombre del cliente', ejemplo: 'Ana' },
});
const uiFlagsRef = ref({ isFetching: false, isSaving: false });
const roleRef = ref('administrator');
const dispatch = vi.fn().mockResolvedValue();
const alert = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter => {
    if (getter === 'helic3Formatos/getFormatos') return formatosRef;
    if (getter === 'helic3Formatos/getMarcadores') return marcadoresRef;
    if (getter === 'helic3Formatos/getUIFlags') return uiFlagsRef;
    return roleRef; // getCurrentRole
  },
}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: clave => clave }) }));
vi.mock('dashboard/composables', () => ({
  useAlert: (...args) => alert(...args),
}));

const montar = () => shallowMount(FormatosPanel);

beforeEach(() => {
  dispatch.mockClear();
  dispatch.mockResolvedValue();
  alert.mockClear();
});

describe('FormatosPanel', () => {
  it('carga formatos y marcadores al montar', () => {
    montar();
    expect(dispatch).toHaveBeenCalledWith('helic3Formatos/fetchFormatos');
    expect(dispatch).toHaveBeenCalledWith('helic3Formatos/fetchMarcadores');
  });

  it('pinta una tarjeta por formato', () => {
    const wrapper = montar();
    expect(wrapper.findAllComponents(FormatoCard)).toHaveLength(1);
  });

  it('copiar un marcador escribe {{NOMBRE}} en el portapapeles', async () => {
    const writeText = vi.fn().mockResolvedValue();
    Object.assign(navigator, { clipboard: { writeText } });
    const wrapper = montar();
    await wrapper.find('[data-testid="copiar-CLIENTE"]').trigger('click');
    expect(writeText).toHaveBeenCalledWith('{{CLIENTE}}');
  });

  it('subir despacha la accion del store', async () => {
    const wrapper = montar();
    wrapper.findComponent(FormatoCard).vm.$emit('subir', {
      formato: formatosRef.value[0],
      archivo: new File(['x'], 'p.docx'),
    });
    await flushPromises();
    expect(dispatch).toHaveBeenCalledWith(
      'helic3Formatos/subirPlantilla',
      expect.objectContaining({ formatoId: 1 })
    );
  });

  describe('subida de una version [FMT-10]', () => {
    const subirEn = wrapper =>
      wrapper.findComponent(FormatoCard).vm.$emit('subir', {
        formato: formatosRef.value[0],
        archivo: new File(['x'], 'p.docx'),
      });

    it('marca la tarjeta como subiendo hasta que el servidor responde', async () => {
      let responder;
      dispatch.mockImplementation(accion =>
        accion === 'helic3Formatos/subirPlantilla'
          ? new Promise(resolve => {
              responder = resolve;
            })
          : Promise.resolve()
      );
      const wrapper = montar();
      subirEn(wrapper);
      await flushPromises();
      expect(wrapper.findComponent(FormatoCard).props('subiendo')).toBe(true);

      responder();
      await flushPromises();
      expect(wrapper.findComponent(FormatoCard).props('subiendo')).toBe(false);
    });

    it('pasa a la tarjeta los errores y el motivo del 422', async () => {
      const error = new Error('422');
      error.response = {
        status: 422,
        data: { errores: ['no se pudo leer el archivo'], motivo: 'ilegible' },
      };
      dispatch.mockImplementation(accion =>
        accion === 'helic3Formatos/subirPlantilla'
          ? Promise.reject(error)
          : Promise.resolve()
      );
      const wrapper = montar();
      subirEn(wrapper);
      await flushPromises();

      const tarjeta = wrapper.findComponent(FormatoCard);
      expect(tarjeta.props('errores')).toEqual(['no se pudo leer el archivo']);
      expect(tarjeta.props('motivo')).toBe('ilegible');
      expect(tarjeta.props('subiendo')).toBe(false);
    });
  });

  it('crear un formato despacha crearFormato con el código derivado del nombre [FMT-06]', async () => {
    const wrapper = shallowMount(FormatosPanel, {
      global: { renderStubDefaultSlot: true },
    });
    await wrapper
      .find('[data-testid="input-nombre"]')
      .setValue('Acta Especial');
    await wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Formatos/crearFormato', {
      nombre: 'Acta Especial',
      codigo: 'acta_especial',
    });
  });

  it('al fallar la creación muestra el mensaje del servidor, no el genérico [#4]', async () => {
    const error = new Error('422');
    error.response = { data: { message: 'Codigo ya ha sido tomado' } };
    dispatch.mockImplementation(accion =>
      accion === 'helic3Formatos/crearFormato'
        ? Promise.reject(error)
        : Promise.resolve()
    );
    const wrapper = shallowMount(FormatosPanel, {
      global: { renderStubDefaultSlot: true },
    });
    await wrapper.find('[data-testid="input-nombre"]').setValue('Visita');
    await wrapper.findComponent(Dialog).vm.$emit('confirm');
    await flushPromises();

    expect(alert).toHaveBeenCalledWith('Codigo ya ha sido tomado');
  });

  it('desactivar un formato despacha desactivarFormato [FMT-06]', async () => {
    const wrapper = montar();
    wrapper.findComponent(FormatoCard).vm.$emit('desactivar', 1);
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith(
      'helic3Formatos/desactivarFormato',
      1
    );
  });

  it('reactivar un formato despacha reactivarFormato [FMT-06]', async () => {
    const wrapper = montar();
    wrapper.findComponent(FormatoCard).vm.$emit('reactivar', 1);
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Formatos/reactivarFormato', 1);
  });

  describe('desactivados y eliminar [FMT-09]', () => {
    const activo = formatosRef.value[0];
    const viejo = { ...activo, id: 2, codigo: 'viejo', activo: false };
    afterEach(() => {
      formatosRef.value = [activo];
    });

    it('un desactivado sale de la lista principal y va a la sección plegada', () => {
      formatosRef.value = [activo, viejo];
      const wrapper = montar();
      const seccion = wrapper.find('[data-testid="desactivados"]');

      expect(seccion.attributes('open')).toBeUndefined();
      const plegadas = seccion.findAllComponents(FormatoCard);
      expect(plegadas.map(c => c.props('formato').id)).toEqual([2]);
      expect(wrapper.findAllComponents(FormatoCard)).toHaveLength(2);
    });

    it('sin desactivados no hay sección', () => {
      expect(montar().find('[data-testid="desactivados"]').exists()).toBe(
        false
      );
    });

    it('eliminar despacha eliminarFormato con id y confirmación [FMT-14]', async () => {
      formatosRef.value = [viejo];
      const wrapper = montar();
      wrapper
        .findComponent(FormatoCard)
        .vm.$emit('eliminar', { id: 2, confirmacion: 'viejo' });
      await flushPromises();

      expect(dispatch).toHaveBeenCalledWith('helic3Formatos/eliminarFormato', {
        id: 2,
        confirmacion: 'viejo',
      });
      expect(alert).toHaveBeenCalledWith('TICKETS.FORMATOS.ELIMINADO');
    });

    it('si el servidor lo rechaza, muestra su causa', async () => {
      formatosRef.value = [viejo];
      const wrapper = montar();
      dispatch.mockRejectedValueOnce({
        response: { status: 422, data: { error: 'ya generó 3 documentos' } },
      });
      wrapper
        .findComponent(FormatoCard)
        .vm.$emit('eliminar', { id: 2, confirmacion: 'viejo' });
      await flushPromises();

      expect(alert).toHaveBeenCalledWith('ya generó 3 documentos');
    });
  });

  it('un fallo al previsualizar no rompe el panel (Review Focus 4)', async () => {
    dispatch.mockImplementation(accion =>
      accion === 'helic3Formatos/vistaPrevia'
        ? Promise.reject(new Error('x'))
        : Promise.resolve()
    );
    const wrapper = montar();
    wrapper.findComponent(FormatoCard).vm.$emit('previsualizar', 10);
    await flushPromises();
    expect(wrapper.exists()).toBe(true);
    expect(wrapper.find('[data-testid="iframe-previa"]').exists()).toBe(false);
  });
});
