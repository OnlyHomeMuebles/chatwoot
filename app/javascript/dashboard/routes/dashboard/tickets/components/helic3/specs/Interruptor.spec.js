import { mount } from '@vue/test-utils';
import Interruptor from '../Interruptor.vue';

const montar = props =>
  mount(Interruptor, { props: { label: 'Reporte SIC', ...props } });

describe('Interruptor.vue (ADM-05)', () => {
  it('se anuncia como interruptor con su nombre y su estado', async () => {
    const wrapper = montar({ modelValue: true });
    expect(wrapper.attributes('role')).toBe('switch');
    expect(wrapper.attributes('aria-label')).toBe('Reporte SIC');
    expect(wrapper.attributes('aria-checked')).toBe('true');
    await wrapper.setProps({ modelValue: false });
    expect(wrapper.attributes('aria-checked')).toBe('false');
  });

  it('al pulsarlo emite el valor contrario', async () => {
    const wrapper = montar({ modelValue: false });
    await wrapper.trigger('click');
    expect(wrapper.emitted('update:modelValue')).toEqual([[true]]);
  });

  it('deshabilitado no responde', async () => {
    const wrapper = montar({ modelValue: true, disabled: true });
    await wrapper.trigger('click');
    expect(wrapper.emitted('update:modelValue')).toBeUndefined();
  });
});
