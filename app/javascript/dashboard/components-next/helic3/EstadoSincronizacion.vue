<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { fechaHora } from 'dashboard/helper/helic3/fecha';

// IND-21: encabezado de sección del Dash CX -- "Sincronizado" / "Cargando…" /
// "Error de conexión" y la hora de la última respuesta del servidor.
const props = defineProps({
  cargando: { type: Boolean, default: false },
  error: { type: Boolean, default: false },
  actualizado: { type: Date, default: null },
});

const { t, locale } = useI18n();

const estado = computed(() => {
  if (props.cargando) {
    return {
      texto: t('HELIC3_INDICADORES.SYNC.LOADING'),
      punto: 'bg-n-amber-9',
    };
  }
  if (props.error) {
    return { texto: t('HELIC3_INDICADORES.SYNC.ERROR'), punto: 'bg-n-ruby-9' };
  }
  return { texto: t('HELIC3_INDICADORES.SYNC.OK'), punto: 'bg-n-teal-9' };
});

const textoActualizado = computed(() =>
  props.actualizado
    ? t('HELIC3_INDICADORES.SYNC.UPDATED', {
        fecha: fechaHora(props.actualizado, locale.value),
      })
    : ''
);
</script>

<template>
  <div
    class="flex flex-wrap items-center justify-end gap-x-4 gap-y-1 text-xs text-n-slate-11"
  >
    <span class="inline-flex items-center gap-1.5">
      <span class="rounded-full size-2" :class="estado.punto" />
      {{ estado.texto }}
    </span>
    <span v-if="textoActualizado">{{ textoActualizado }}</span>
  </div>
</template>
