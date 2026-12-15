<script setup>
// IND-21: tooltip propio de las gráficas SVG (el <title> nativo del navegador
// tarda en salir). x/y llegan en % del área de la gráfica, así que sirve igual
// para las que escalan con viewBox y para las de alto fijo.
defineProps({
  x: { type: Number, required: true },
  y: { type: Number, required: true },
  titulo: { type: String, default: '' },
  lineas: { type: Array, required: true }, // [{ etiqueta, valor, color? }]
});
</script>

<template>
  <div
    role="tooltip"
    class="absolute z-10 px-2.5 py-1.5 text-xs whitespace-nowrap rounded-lg shadow-md pointer-events-none -translate-x-1/2 -translate-y-full -mt-2 bg-n-solid-3 outline outline-1 outline-n-weak text-n-slate-12"
    :style="{ left: `${x}%`, top: `${y}%` }"
  >
    <p v-if="titulo" class="mb-0.5 font-medium">{{ titulo }}</p>
    <p
      v-for="linea in lineas"
      :key="linea.etiqueta"
      class="flex items-center gap-1.5 text-n-slate-11"
    >
      <span v-if="linea.color" class="size-2 rounded-sm" :class="linea.color" />
      {{ linea.etiqueta }}:
      <span class="font-medium tabular-nums text-n-slate-12">
        {{ linea.valor }}
      </span>
    </p>
  </div>
</template>
