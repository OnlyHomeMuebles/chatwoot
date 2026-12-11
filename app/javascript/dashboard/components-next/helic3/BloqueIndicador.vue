<script setup>
// IND-21: bloque de indicador del Dash CX -- tarjeta con el título en
// mayúsculas pequeñas, subtítulo opcional y las acciones (quitar filtro,
// descargar CSV, volver) a la derecha.
defineProps({
  titulo: { type: String, required: true },
  subtitulo: { type: String, default: '' },
});
</script>

<template>
  <section
    class="min-w-0 p-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
  >
    <header class="flex items-start justify-between gap-3 mb-3">
      <div class="min-w-0">
        <h3
          class="text-xs font-semibold tracking-wide uppercase text-n-slate-11"
        >
          {{ titulo }}
        </h3>
        <p v-if="subtitulo" class="mt-1 text-xs text-n-slate-10">
          {{ subtitulo }}
        </p>
      </div>
      <div v-if="$slots.acciones" class="flex items-center gap-1 shrink-0">
        <slot name="acciones" />
      </div>
    </header>
    <slot />
  </section>
</template>
