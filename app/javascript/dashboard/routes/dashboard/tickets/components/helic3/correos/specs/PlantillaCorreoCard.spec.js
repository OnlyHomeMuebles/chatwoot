import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import PlantillaCorreoCard from '../PlantillaCorreoCard.vue';
import Editor from 'dashboard/components-next/Editor/Editor.vue';
import Select from 'dashboard/components-next/select/Select.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: clave => clave }) }));

const plantilla = {
  id: 1,
  disparador: 'proceso_garantia',
  proceso_garantia_id: 5,
  proceso_nombre: 'Visita técnica',
  asunto: 'Hola {{CLIENTE}}',
  cuerpo: 'Cuerpo original',
  activo: true,
};

const GRUPOS = [
  { label: 'Garantía', options: [{ value: 'proceso:5', label: 'Visita' }] },
  { label: 'Cierre', options: [{ value: 'cierre_caso', label: 'Cierre' }] },
];

// la tarjeta nace plegada; montar() la abre para probar la edicion.
const montarPlegada = (props = {}) =>
  shallowMount(PlantillaCorreoCard, {
    props: { plantilla, esAdmin: true, ...props },
  });

const montar = (props = {}) => {
  const wrapper = montarPlegada(props);
  wrapper.find('[data-testid="encabezado-plantilla"]').element.click();
  return wrapper;
};

describe('PlantillaCorreoCard', () => {
  it('el titulo dice a que evento responde y debajo va el asunto', () => {
    const wrapper = montarPlegada();
    expect(wrapper.text()).toContain('TICKETS.CORREOS.DISPARADOR_PROCESO');
    expect(wrapper.text()).toContain('Hola {{CLIENTE}}');
  });

  it('una plantilla de cierre dice "se cierra el caso"', () => {
    const wrapper = montarPlegada({
      plantilla: {
        ...plantilla,
        disparador: 'cierre_caso',
        proceso_garantia_id: null,
        proceso_nombre: null,
      },
    });
    expect(wrapper.text()).toContain('TICKETS.CORREOS.DISPARADOR_CIERRE');
  });

  // COR-06: la lista es larga; cada plantilla se abre y se cierra.
  it('nace plegada: muestra titulo, disparador y estado, sin el formulario', () => {
    const wrapper = montarPlegada();
    expect(wrapper.text()).toContain('TICKETS.CORREOS.DISPARADOR_PROCESO');
    expect(wrapper.find('[data-testid="contenido-plantilla"]').exists()).toBe(
      false
    );
  });

  it('al hacer clic en el encabezado se abre y se vuelve a cerrar', async () => {
    const wrapper = montarPlegada();
    const encabezado = wrapper.find('[data-testid="encabezado-plantilla"]');

    await encabezado.trigger('click');
    expect(wrapper.find('[data-testid="contenido-plantilla"]').exists()).toBe(
      true
    );
    expect(encabezado.attributes('aria-expanded')).toBe('true');

    await encabezado.trigger('click');
    expect(wrapper.find('[data-testid="contenido-plantilla"]').exists()).toBe(
      false
    );
  });

  it('guardar no emite nada mientras no cambie asunto o cuerpo', async () => {
    const wrapper = montar();
    await nextTick();
    await wrapper.find('[data-testid="btn-guardar"]').trigger('click');
    expect(wrapper.emitted('guardar')).toBeUndefined();

    await wrapper.find('[data-testid="input-asunto"]').setValue('Nuevo asunto');
    await wrapper.find('[data-testid="btn-guardar"]').trigger('click');
    expect(wrapper.emitted('guardar')).toHaveLength(1);
  });

  it('guardar emite asunto, cuerpo (del editor) y disparador del id correspondiente', async () => {
    const wrapper = montar();
    await nextTick();
    wrapper.findComponent(Editor).vm.$emit('update:modelValue', 'Cuerpo nuevo');
    await nextTick();
    expect(wrapper.find('[data-testid="sin-guardar"]').exists()).toBe(true);
    await wrapper.find('[data-testid="btn-guardar"]').trigger('click');

    expect(wrapper.emitted('guardar')[0]).toEqual([
      {
        id: 1,
        data: {
          asunto: 'Hola {{CLIENTE}}',
          cuerpo: 'Cuerpo nuevo',
          disparador: 'proceso_garantia',
          proceso_garantia_id: 5,
        },
      },
    ]);
  });

  // COR-07: el disparador se ve y se puede cambiar con el Select de Nogal.
  it('cambiar el disparador al cierre del caso se guarda sin proceso', async () => {
    const wrapper = montar({ gruposDisparador: GRUPOS });
    await nextTick();
    expect(wrapper.findComponent(Select).props('groups')).toEqual(GRUPOS);
    wrapper.findComponent(Select).vm.$emit('update:modelValue', 'cierre_caso');
    await nextTick();
    await wrapper.find('[data-testid="btn-guardar"]').trigger('click');

    expect(wrapper.emitted('guardar')[0][0].data).toMatchObject({
      disparador: 'cierre_caso',
      proceso_garantia_id: null,
    });
  });

  it('eliminar emite la plantilla', async () => {
    const wrapper = montar();
    await nextTick();
    wrapper.findComponent({ name: 'ConfirmButton' }).vm.$emit('click');
    expect(wrapper.emitted('eliminar')).toEqual([[plantilla]]);
  });

  it('un agente ve a que responde el correo, sin poder cambiarlo', async () => {
    const wrapper = montar({ esAdmin: false });
    await nextTick();
    expect(wrapper.find('[data-testid="select-disparador"]').exists()).toBe(
      false
    );
    expect(wrapper.find('[data-testid="texto-disparador"]').text()).toBe(
      'TICKETS.CORREOS.DISPARADOR_PROCESO'
    );
  });

  it('previsualizar emite el borrador (aun sin guardar) sin pedir permiso de admin', async () => {
    const wrapper = montar({ esAdmin: false });
    await nextTick();
    await wrapper.find('[data-testid="btn-previa"]').trigger('click');
    expect(wrapper.emitted('previsualizar')).toEqual([
      [{ id: 1, asunto: 'Hola {{CLIENTE}}', cuerpo: 'Cuerpo original' }],
    ]);
  });

  it('un agente (no admin) no ve los controles de edicion', async () => {
    const wrapper = montar({ esAdmin: false });
    await nextTick();
    expect(wrapper.find('[data-testid="btn-guardar"]').exists()).toBe(false);
    expect(wrapper.find('[data-testid="btn-prueba"]').exists()).toBe(false);
    expect(wrapper.find('[data-testid="btn-alternar-activo"]').exists()).toBe(
      false
    );
  });

  it('alternarActivo emite la plantilla completa', async () => {
    const wrapper = montar();
    await nextTick();
    await wrapper.find('[data-testid="btn-alternar-activo"]').trigger('click');
    expect(wrapper.emitted('alternarActivo')).toEqual([[plantilla]]);
  });
});
