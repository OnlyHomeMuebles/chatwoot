<script setup>
// Interruptor de Helic3 (ADM-05): 40 × 24 px, verde encendido y con deshabilitado.
// No guarda estado propio: quien lo usa decide si el cambio se aplica, asi la fila
// de una tabla sigue mostrando lo que dice el servidor.
defineProps({
  modelValue: { type: Boolean, default: false },
  label: { type: String, required: true },
  disabled: { type: Boolean, default: false },
});

const emit = defineEmits(['update:modelValue']);
</script>

<template>
  <button
    type="button"
    role="switch"
    class="flex items-center w-10 h-6 p-0.5 rounded-full transition-colors shrink-0 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-n-blue-9 disabled:cursor-not-allowed"
    :class="modelValue ? 'bg-n-teal-9' : 'bg-n-slate-6'"
    :aria-checked="modelValue"
    :aria-label="label"
    :disabled="disabled"
    @click="emit('update:modelValue', !modelValue)"
  >
    <span
      class="block transition-transform bg-white rounded-full shadow size-5"
      :class="modelValue ? 'ltr:translate-x-4 rtl:-translate-x-4' : ''"
    />
  </button>
</template>
