<script setup>
import { computed, onMounted, ref } from 'vue';

// BAN-09: caja flotante de un filtro de la bandeja, abierta justo debajo de su
// boton. La comparten la barra, los menus de columna (BAN-10) y los rangos de
// fecha. Se alinea al inicio del boton; si asi no cabe en la ventana (un filtro
// cerca del borde) o quien la usa lo pide, se alinea al final.
const props = defineProps({
  alFinal: { type: Boolean, default: false },
});

// Lo que la tarjeta de la bandeja deja entre su borde y el de la ventana.
const MARGEN_PX = 24;
const caja = ref(null);
const desborda = ref(false);

onMounted(() => {
  const { left, right } = caja.value.getBoundingClientRect();
  desborda.value = right > window.innerWidth - MARGEN_PX || left < MARGEN_PX;
});

const finalActivo = computed(() => props.alFinal || desborda.value);
</script>

<template>
  <div
    ref="caja"
    class="absolute z-50 flex flex-col gap-1 p-2 mt-1 overflow-y-auto shadow-lg top-full w-72 max-h-[26rem] rounded-xl bg-n-alpha-3 backdrop-blur-[100px] outline outline-1 outline-n-container"
    :class="finalActivo ? 'end-0' : 'start-0'"
  >
    <slot />
  </div>
</template>
