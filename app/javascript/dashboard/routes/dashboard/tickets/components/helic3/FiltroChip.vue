<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// BAN-03 (opción A): filtro de la bandeja en forma de chip. Inactivo muestra solo
// el nombre ("Categoría"); activo muestra el valor elegido ("Categoría: Garantía")
// en azul con una × para quitarlo. El contenido del menú lo pone quien lo usa por
// el slot (un DropdownMenu o un panel propio); el slot recibe `cerrar`.
defineProps({
  label: { type: String, required: true },
  // texto del valor elegido; vacío = filtro inactivo
  resumen: { type: String, default: '' },
});

const emit = defineEmits(['limpiar']);
const { t } = useI18n();
const abierto = ref(false);
const cerrar = () => {
  abierto.value = false;
};
const limpiar = () => {
  abierto.value = false;
  emit('limpiar');
};
</script>

<template>
  <div v-on-clickaway="cerrar" class="relative">
    <div
      class="flex items-center h-8 text-sm border rounded-full"
      :class="
        resumen
          ? 'bg-n-blue-3 border-n-blue-4 text-n-blue-11'
          : 'bg-n-solid-1 border-n-weak text-n-slate-11 hover:text-n-slate-12'
      "
    >
      <button
        type="button"
        class="flex items-center h-full gap-1.5 ltr:pl-3 rtl:pr-3"
        :class="
          resumen ? 'ltr:pr-1 rtl:pl-1 font-medium' : 'ltr:pr-2.5 rtl:pl-2.5'
        "
        :aria-expanded="abierto"
        @click="abierto = !abierto"
      >
        <span class="truncate max-w-72">
          {{ resumen ? `${label}: ${resumen}` : label }}
        </span>
        <Icon
          v-if="!resumen"
          icon="i-lucide-chevron-down"
          class="size-3.5 shrink-0"
        />
      </button>
      <button
        v-if="resumen"
        type="button"
        class="flex items-center justify-center rounded-full size-6 shrink-0 ltr:mr-1 rtl:ml-1 hover:bg-n-blue-4"
        :aria-label="t('TICKETS.INBOX.FILTERS.REMOVE', { filter: label })"
        @click="limpiar"
      >
        <Icon icon="i-lucide-x" class="size-3.5 shrink-0" />
      </button>
    </div>
    <slot v-if="abierto" :cerrar="cerrar" />
  </div>
</template>
