<script setup>
// IND-21: tarjeta de indicador del Dash CX -- borde izquierdo de color, nombre
// en mayúsculas pequeñas y el valor grande. Los colores son tokens del CRM
// (funcionan en claro y oscuro); no hay "cian" entre los tokens n-*, así que
// esa tarjeta usa iris. IND-26: ruby para el plazo legal vencido.
const props = defineProps({
  label: { type: String, required: true },
  valor: { type: [String, Number], default: null },
  descripcion: { type: String, default: '' },
  color: {
    type: String,
    default: 'blue',
    validator: valor =>
      ['blue', 'teal', 'amber', 'iris', 'ruby', 'slate'].includes(valor),
  },
});

const COLORES = {
  blue: 'border-n-blue-9 text-n-blue-11',
  teal: 'border-n-teal-9 text-n-teal-11',
  amber: 'border-n-amber-9 text-n-amber-11',
  iris: 'border-n-iris-9 text-n-iris-11',
  ruby: 'border-n-ruby-9 text-n-ruby-11',
  slate: 'border-n-slate-8 text-n-slate-12',
};
</script>

<template>
  <div
    class="p-4 min-w-0 border-s-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
    :class="COLORES[props.color]"
  >
    <p
      class="text-xs font-medium tracking-wide uppercase truncate text-n-slate-11"
    >
      {{ label }}
    </p>
    <p class="mt-2 text-2xl font-semibold tabular-nums">
      {{ valor ?? '—' }}
    </p>
    <p v-if="descripcion" class="mt-1 text-xs text-n-slate-11">
      {{ descripcion }}
    </p>
  </div>
</template>
