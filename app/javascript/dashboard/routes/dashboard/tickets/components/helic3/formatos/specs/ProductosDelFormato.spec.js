import { mount, flushPromises } from '@vue/test-utils';
import ProductosDelFormato from '../ProductosDelFormato.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
  }),
}));

const CAMPOS = [
  { clave: 'PRODUCTO', tipo: 'texto', etiqueta: 'Elemento original' },
  { clave: 'PRODUCTO_NUEVO', tipo: 'texto', etiqueta: 'Elemento nuevo' },
];

const montar = (props = {}) =>
  mount(ProductosDelFormato, {
    attachTo: document.body,
    props: {
      campos: CAMPOS,
      nombreSet: 'Juego de comedor Ana Nuez',
      modelValue: [{ PRODUCTO: 'Silla', PRODUCTO_NUEVO: 'Silla nueva' }],
      maximo: 20,
      ...props,
    },
    global: {
      stubs: {
        Button: {
          template: '<button v-bind="$attrs"><slot />{{ label }}</button>',
          props: ['label'],
        },
      },
    },
  });

describe('ProductosDelFormato.vue (FMT-08)', () => {
  it('muestra la cabecera del set con el nombre del ítem, de solo lectura', () => {
    const wrapper = montar();
    expect(wrapper.find('[data-testid="cabecera-set"]').text()).toContain(
      'Juego de comedor Ana Nuez'
    );
  });

  it('pinta una casilla por campo en cada fila con su valor', () => {
    const wrapper = montar({
      modelValue: [
        { PRODUCTO: 'Silla', PRODUCTO_NUEVO: 'Silla nueva' },
        { PRODUCTO: 'Mesa', PRODUCTO_NUEVO: 'Mesa nueva' },
      ],
    });
    expect(wrapper.find('[data-testid="campo-0-PRODUCTO"]').element.value).toBe(
      'Silla'
    );
    expect(
      wrapper.find('[data-testid="campo-1-PRODUCTO_NUEVO"]').element.value
    ).toBe('Mesa nueva');
  });

  it('al escribir en una casilla emite la fila actualizada (update:modelValue)', async () => {
    const wrapper = montar();
    await wrapper
      .find('[data-testid="campo-0-PRODUCTO_NUEVO"]')
      .setValue('Silla Turín');

    const emitido = wrapper.emitted('update:modelValue').at(-1)[0];
    expect(emitido[0]).toEqual({
      PRODUCTO: 'Silla',
      PRODUCTO_NUEVO: 'Silla Turín',
    });
  });

  it('«Agregar elemento» emite una fila vacía al final', async () => {
    const wrapper = montar();
    await wrapper.find('[data-testid="agregar"]').trigger('click');

    const emitido = wrapper.emitted('update:modelValue').at(-1)[0];
    expect(emitido).toHaveLength(2);
    expect(emitido[1]).toEqual({ PRODUCTO: '', PRODUCTO_NUEVO: '' });
  });

  it('la papelera aparece solo con más de una fila', () => {
    const una = montar({
      modelValue: [{ PRODUCTO: 'A', PRODUCTO_NUEVO: 'B' }],
    });
    expect(una.find('[data-testid="quitar-0"]').exists()).toBe(false);

    const dos = montar({ modelValue: [{ PRODUCTO: 'A' }, { PRODUCTO: 'B' }] });
    expect(dos.find('[data-testid="quitar-1"]').exists()).toBe(true);
  });

  it('la papelera emite la lista sin esa fila', async () => {
    const wrapper = montar({
      modelValue: [{ PRODUCTO: 'A' }, { PRODUCTO: 'B' }],
    });
    await wrapper.find('[data-testid="quitar-0"]').trigger('click');

    expect(wrapper.emitted('update:modelValue').at(-1)[0]).toEqual([
      { PRODUCTO: 'B' },
    ]);
  });

  it('«Agregar elemento» desaparece al llegar al máximo', () => {
    const filas = Array.from({ length: 20 }, () => ({
      PRODUCTO: 'x',
      PRODUCTO_NUEVO: 'y',
    }));
    const wrapper = montar({ modelValue: filas, maximo: 20 });
    expect(wrapper.find('[data-testid="agregar"]').exists()).toBe(false);
  });

  it('muestra el contador de elementos', () => {
    const wrapper = montar({
      modelValue: [{ PRODUCTO: 'A' }, { PRODUCTO: 'B' }],
      maximo: 20,
    });
    expect(wrapper.find('[data-testid="contador"]').text()).toContain('2');
  });

  it('marca en rojo una casilla que queda vacía solo después de salir de ella', async () => {
    const wrapper = montar({
      modelValue: [{ PRODUCTO: 'A', PRODUCTO_NUEVO: '' }],
    });
    const casilla = wrapper.find('[data-testid="campo-0-PRODUCTO_NUEVO"]');

    // al abrir, aunque esté vacía, no se marca
    expect(casilla.classes()).not.toContain('border-n-ruby-8');

    await casilla.trigger('blur');
    expect(casilla.classes()).toContain('border-n-ruby-8');
  });

  it('al agregar un elemento, el foco va a la primera casilla de la fila nueva', async () => {
    const wrapper = montar({
      modelValue: [{ PRODUCTO: 'Silla', PRODUCTO_NUEVO: 'Silla nueva' }],
    });
    await wrapper.find('[data-testid="agregar"]').trigger('click');
    // el padre aplica el update:modelValue; aquí lo simulamos con setProps
    await wrapper.setProps({
      modelValue: [
        { PRODUCTO: 'Silla', PRODUCTO_NUEVO: 'Silla nueva' },
        { PRODUCTO: '', PRODUCTO_NUEVO: '' },
      ],
    });
    await flushPromises();

    expect(document.activeElement?.getAttribute('data-testid')).toBe(
      'campo-1-PRODUCTO'
    );
  });
});
