import { shallowMount, flushPromises } from '@vue/test-utils';
import { ref } from 'vue';
import CorreosPanel from '../CorreosPanel.vue';
import PlantillaCorreoCard from '../PlantillaCorreoCard.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Editor from 'dashboard/components-next/Editor/Editor.vue';

const plantillasRef = ref([
  {
    id: 1,
    disparador: 'proceso_garantia',
    proceso_garantia_id: 10,
    proceso_nombre: 'Visita técnica',
    asunto: 'Hola {{CLIENTE}}',
    cuerpo: 'x',
    activo: true,
  },
]);
const marcadoresRef = ref({
  CLIENTE: { descripcion: 'Nombre del cliente', ejemplo: 'Ana' },
});
const procesosGarantia = [
  { id: 10, nombre: 'Visita técnica', activo: true },
  { id: 20, nombre: 'Garantía negada', activo: true },
  { id: 30, nombre: 'Proceso inactivo', activo: false },
];
const roleRef = ref('administrator');
const userRef = ref({ email: 'karen@onlyhome.co' });
const dispatch = vi.fn().mockResolvedValue();
const alert = vi.fn();

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
  useMapGetter: getter => {
    if (getter === 'helic3Correos/getPlantillas') return plantillasRef;
    if (getter === 'helic3Formatos/getMarcadores') return marcadoresRef;
    if (getter === 'pqrCatalogos/getCatalogo') {
      return ref(tipo => {
        if (tipo === 'procesos_garantia') return procesosGarantia;
        return [];
      });
    }
    if (getter === 'getCurrentUser') return userRef;
    return roleRef; // getCurrentRole
  },
}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: clave => clave }) }));
vi.mock('dashboard/composables', () => ({
  useAlert: (...args) => alert(...args),
}));

const montar = () =>
  shallowMount(CorreosPanel, { global: { renderStubDefaultSlot: true } });

beforeEach(() => {
  dispatch.mockClear();
  dispatch.mockResolvedValue();
  alert.mockClear();
});

describe('CorreosPanel', () => {
  it('carga plantillas, marcadores y el catalogo de procesos al montar', () => {
    montar();
    expect(dispatch).toHaveBeenCalledWith('helic3Correos/fetchPlantillas');
    expect(dispatch).toHaveBeenCalledWith('helic3Formatos/fetchMarcadores');
    expect(dispatch).toHaveBeenCalledWith(
      'pqrCatalogos/fetchCatalogo',
      'procesos_garantia'
    );
    // COR-07: dev no envia correos por etapa de PQR, asi que no se piden.
    expect(dispatch).not.toHaveBeenCalledWith(
      'pqrCatalogos/fetchCatalogo',
      'etapas_pqr'
    );
  });

  it('pinta una tarjeta por plantilla', () => {
    const wrapper = montar();
    expect(wrapper.findAllComponents(PlantillaCorreoCard)).toHaveLength(1);
  });

  it('guardar despacha actualizarPlantilla con los datos emitidos', async () => {
    const wrapper = montar();
    wrapper.findComponent(PlantillaCorreoCard).vm.$emit('guardar', {
      id: 1,
      data: { asunto: 'Nuevo', cuerpo: 'x' },
    });
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Correos/actualizarPlantilla', {
      id: 1,
      data: { asunto: 'Nuevo', cuerpo: 'x' },
    });
  });

  it('alternarActivo invierte el valor actual', async () => {
    const wrapper = montar();
    wrapper
      .findComponent(PlantillaCorreoCard)
      .vm.$emit('alternarActivo', plantillasRef.value[0]);
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Correos/actualizarPlantilla', {
      id: 1,
      data: { activo: false },
    });
  });

  it('previsualizar pide el borrador y lo muestra en un dialogo con iframe', async () => {
    dispatch.mockImplementation(accion =>
      accion === 'helic3Correos/vistaPrevia'
        ? Promise.resolve({ asunto: 'Asunto real', cuerpo_html: '<p>Hola</p>' })
        : Promise.resolve()
    );
    const wrapper = montar();
    const borrador = { id: 1, asunto: 'A', cuerpo: '**B**' };
    wrapper
      .findComponent(PlantillaCorreoCard)
      .vm.$emit('previsualizar', borrador);
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith(
      'helic3Correos/vistaPrevia',
      borrador
    );
    const dialogo = wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('title') === 'Asunto real');
    expect(dialogo).toBeTruthy();
    expect(wrapper.find('[data-testid="iframe-previa"]').exists()).toBe(true);
  });

  it('un fallo al previsualizar no rompe el panel', async () => {
    dispatch.mockImplementation(accion =>
      accion === 'helic3Correos/vistaPrevia'
        ? Promise.reject(new Error('x'))
        : Promise.resolve()
    );
    const wrapper = montar();
    wrapper
      .findComponent(PlantillaCorreoCard)
      .vm.$emit('previsualizar', { id: 1, asunto: 'A', cuerpo: 'B' });
    await flushPromises();

    expect(wrapper.exists()).toBe(true);
    expect(wrapper.find('[data-testid="iframe-previa"]').exists()).toBe(false);
  });

  it('prueba: pide el destinatario (por defecto el del usuario) y envia a ese correo', async () => {
    const wrapper = montar();
    wrapper.findComponent(PlantillaCorreoCard).vm.$emit('prueba', 1);
    await flushPromises();

    const input = wrapper.find('[data-testid="input-prueba-destinatario"]');
    expect(input.element.value).toBe('karen@onlyhome.co');

    await input.setValue('pruebas@example.com');
    const dialogo = wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('title') === 'TICKETS.CORREOS.PRUEBA_TITULO');
    dialogo.vm.$emit('confirm');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Correos/enviarPrueba', {
      id: 1,
      destinatario: 'pruebas@example.com',
    });
    expect(alert).toHaveBeenCalledWith('TICKETS.CORREOS.PRUEBA_ENVIADA');
  });

  it('prueba: no deja confirmar con algo que no es un correo', async () => {
    const wrapper = montar();
    wrapper.findComponent(PlantillaCorreoCard).vm.$emit('prueba', 1);
    await flushPromises();
    await wrapper
      .find('[data-testid="input-prueba-destinatario"]')
      .setValue('no-es-correo');

    const dialogo = wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('title') === 'TICKETS.CORREOS.PRUEBA_TITULO');
    expect(dialogo.props('disableConfirmButton')).toBe(true);
  });

  it('si el servidor rechaza la prueba, muestra su motivo', async () => {
    dispatch.mockImplementation(accion =>
      accion === 'helic3Correos/enviarPrueba'
        ? Promise.reject(
            Object.assign(new Error('422'), {
              response: {
                status: 422,
                data: { error: 'Bandeja no conectada' },
              },
            })
          )
        : Promise.resolve()
    );
    const wrapper = montar();
    wrapper.findComponent(PlantillaCorreoCard).vm.$emit('prueba', 1);
    await flushPromises();
    wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('title') === 'TICKETS.CORREOS.PRUEBA_TITULO')
      .vm.$emit('confirm');
    await flushPromises();

    expect(alert).toHaveBeenCalledWith('Bandeja no conectada');
  });

  // COR-07: un correo nuevo para cualquier disparador libre (proceso o cierre).
  const dialogoNuevo = wrapper =>
    wrapper
      .findAllComponents(Dialog)
      .find(d => d.props('confirmButtonLabel') === 'TICKETS.CORREOS.CREAR');

  it('el selector del correo nuevo ofrece procesos activos y el cierre, con lo ya usado deshabilitado', async () => {
    const wrapper = montar();
    await wrapper.find('[data-testid="btn-nuevo-correo"]').trigger('click');

    const grupos = dialogoNuevo(wrapper).findComponent(Select).props('groups');
    expect(grupos.map(g => g.label)).toEqual([
      'TICKETS.CORREOS.GRUPO_GARANTIA',
      'TICKETS.CORREOS.GRUPO_CIERRE',
    ]);
    const valores = grupos.flatMap(g => g.options.map(o => o.value));
    expect(valores).toEqual(['proceso:10', 'proceso:20', 'cierre_caso']);
    const deshabilitados = grupos
      .flatMap(g => g.options)
      .filter(o => o.disabled)
      .map(o => o.value);
    expect(deshabilitados).toEqual(['proceso:10']); // ya tiene plantilla; el 30 esta inactivo
  });

  it('crear un correo para un proceso despacha crearPlantilla con el proceso', async () => {
    const wrapper = montar();
    await wrapper.find('[data-testid="btn-nuevo-correo"]').trigger('click');
    const dialogo = dialogoNuevo(wrapper);
    dialogo.findComponent(Select).vm.$emit('update:modelValue', 'proceso:20');
    await wrapper
      .find('[data-testid="input-nuevo-asunto"]')
      .setValue('Garantía negada');
    dialogo.findComponent(Editor).vm.$emit('update:modelValue', '**Hola**');
    await flushPromises();
    dialogo.vm.$emit('confirm');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Correos/crearPlantilla', {
      disparador: 'proceso_garantia',
      proceso_garantia_id: 20,
      asunto: 'Garantía negada',
      cuerpo: '**Hola**',
    });
  });

  it('no deja crear sin elegir cuando se envia', async () => {
    const wrapper = montar();
    await wrapper.find('[data-testid="btn-nuevo-correo"]').trigger('click');
    await wrapper.find('[data-testid="input-nuevo-asunto"]').setValue('Asunto');
    expect(dialogoNuevo(wrapper).props('disableConfirmButton')).toBe(true);
  });

  it('eliminar despacha eliminarPlantilla y avisa', async () => {
    const wrapper = montar();
    wrapper
      .findComponent(PlantillaCorreoCard)
      .vm.$emit('eliminar', plantillasRef.value[0]);
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith('helic3Correos/eliminarPlantilla', 1);
    expect(alert).toHaveBeenCalledWith('TICKETS.CORREOS.ELIMINADA');
  });

  it('copiar un marcador escribe {{NOMBRE}} en el portapapeles', async () => {
    const writeText = vi.fn().mockResolvedValue();
    Object.assign(navigator, { clipboard: { writeText } });
    const wrapper = montar();
    await wrapper.find('[data-testid="copiar-CLIENTE"]').trigger('click');
    expect(writeText).toHaveBeenCalledWith('{{CLIENTE}}');
  });
});
