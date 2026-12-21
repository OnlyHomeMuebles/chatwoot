import { mount } from '@vue/test-utils';
import VersionesFormato from '../VersionesFormato.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (clave, datos) =>
      datos ? `${clave}:${Object.values(datos).join()}` : clave,
  }),
}));

const V = 'TICKETS.FORMATOS.VERSIONES';
const subida = { subido_por: 'Karen', subida_at: '2026-12-01T15:00:00Z' };
const formato = {
  nombre: 'Visita',
  versiones: [
    { id: 3, version: 3, estado: 'borrador', documentos: 0, ...subida },
    { id: 2, version: 2, estado: 'activa', documentos: 1, ...subida },
    { id: 1, version: 1, estado: 'retirada', documentos: 4, ...subida },
  ],
};

const cerrar = vi.fn();
const montar = (esAdmin = true) =>
  mount(VersionesFormato, {
    props: { formato, esAdmin },
    global: {
      stubs: {
        Dialog: {
          template: '<div><slot /></div>',
          methods: { open() {}, close: cerrar },
        },
        Button: {
          props: ['label'],
          template: '<button>{{ label }}</button>',
        },
      },
    },
  });
const boton = (wrapper, version, accion) =>
  wrapper.find(`[data-testid="version-${version}"] [data-testid="${accion}"]`);

describe('VersionesFormato [FMT-13]', () => {
  it('una retirada se ve con su estado, quién la subió y sus documentos', () => {
    const texto = montar().find('[data-testid="version-1"]').text();
    expect(texto).toContain(`${V}.ESTADO_RETIRADA`);
    expect(texto).toContain(`${V}.SUBIDA:Karen,`);
    expect(texto).toContain(`${V}.DOCUMENTOS:4`);
  });

  it('todas ofrecen vista previa y descarga, también a un agente', async () => {
    const wrapper = montar(false);
    await boton(wrapper, 1, 'version-descargar').trigger('click');
    await boton(wrapper, 1, 'version-previa').trigger('click');
    expect(wrapper.findAll('[data-testid="version-previa"]')).toHaveLength(3);
    expect(wrapper.emitted('descargar')).toEqual([[1]]);
    expect(wrapper.emitted('previsualizar')).toEqual([[1]]);
    expect(cerrar).toHaveBeenCalled();
  });

  it('un agente no puede activar ni descartar', () => {
    const wrapper = montar(false);
    expect(wrapper.find('[data-testid="version-activar"]').exists()).toBe(
      false
    );
    expect(wrapper.find('[data-testid="version-descartar"]').exists()).toBe(
      false
    );
  });

  it('un admin vuelve a una retirada o activa un borrador, no la que ya está activa', async () => {
    const wrapper = montar();
    expect(boton(wrapper, 1, 'version-activar').text()).toBe(`${V}.VOLVER`);
    expect(boton(wrapper, 2, 'version-activar').exists()).toBe(false);
    expect(boton(wrapper, 3, 'version-activar').text()).toBe(
      'TICKETS.FORMATOS.ACTIVAR'
    );
    await boton(wrapper, 1, 'version-activar').trigger('click');
    expect(wrapper.emitted('activar')[0][0].id).toBe(1);
  });

  it('solo el borrador se puede descartar: una con documentos nunca', () => {
    const wrapper = montar();
    expect(boton(wrapper, 3, 'version-descartar').exists()).toBe(true);
    expect(boton(wrapper, 2, 'version-descartar').exists()).toBe(false);
    expect(boton(wrapper, 1, 'version-descartar').exists()).toBe(false);
  });
});
