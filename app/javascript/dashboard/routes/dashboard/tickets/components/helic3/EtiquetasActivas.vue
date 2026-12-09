<script setup>
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// BAN-09: fila de filtros activos debajo de la barra: «N resultados con:», una
// etiqueta por filtro (de la barra, las pestañas o el panel) con su ✕, y
// «Limpiar todo». Quien la usa la muestra solo con filtros activos.
defineProps({
  // [{ clave, nombre, valor }] de useRotulosFiltros
  etiquetas: { type: Array, required: true },
  total: { type: Number, default: 0 },
});

const emit = defineEmits(['quitar', 'limpiarTodo']);
const { t } = useI18n();
</script>

<template>
  <div class="flex flex-wrap items-center gap-2">
    <span class="text-sm text-n-slate-11">
      {{ t('TICKETS.INBOX.ACTIVE_FILTERS.RESULTS', { n: total }, total) }}
    </span>
    <span
      v-for="etiqueta in etiquetas"
      :key="etiqueta.clave"
      class="flex items-center h-7 gap-1 text-sm rounded-full ps-2.5 pe-1 bg-n-alpha-2 text-n-slate-12"
    >
      <span class="truncate max-w-72">
        <span class="text-n-slate-11">{{ `${etiqueta.nombre}:` }}</span>
        {{ etiqueta.valor }}
      </span>
      <button
        type="button"
        class="flex items-center justify-center rounded-full size-5 shrink-0 hover:bg-n-alpha-3 text-n-slate-11"
        :aria-label="
          t('TICKETS.INBOX.FILTERS.REMOVE', { filter: etiqueta.nombre })
        "
        @click="emit('quitar', etiqueta.clave)"
      >
        <Icon icon="i-lucide-x" class="size-3 shrink-0" />
      </button>
    </span>
    <button
      type="button"
      class="text-sm text-n-blue-11 hover:underline"
      @click="emit('limpiarTodo')"
    >
      {{ t('TICKETS.INBOX.ACTIVE_FILTERS.CLEAR_ALL') }}
    </button>
  </div>
</template>
