<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import PanelFiltro from './PanelFiltro.vue';
import ListaOpciones from './ListaOpciones.vue';

// BAN-10: menu propio de cada columna de la bandeja. Arriba, los dos ordenes de
// la columna con su nombre («A → Z», «Vence primero»...) y «Quitar orden» si la
// columna ordena; abajo, el filtro de la columna (el mismo de la barra, por el
// slot). El orden lo resuelve el servidor: se emite 'asc', 'desc' o '' (el orden
// por defecto, BAN-06). Se cierra al elegir, con Esc o con un clic afuera.
const props = defineProps({
  label: { type: String, required: true },
  // clave de orden que entiende el backend
  columna: { type: String, required: true },
  // orden vigente de la bandeja: { sort, direction }
  orden: { type: Object, default: () => ({ sort: '', direction: '' }) },
  // filtros activos de la columna (se ven como numero en la cabecera)
  activos: { type: Number, default: 0 },
  // las columnas cerca del borde derecho abren hacia la izquierda
  alinearFinal: { type: Boolean, default: false },
});

const emit = defineEmits(['ordenar']);
const { t } = useI18n();
const abierto = ref(false);
const cerrar = () => {
  abierto.value = false;
};
useEventListener(document, 'keydown', evento => {
  if (evento.key === 'Escape') cerrar();
});

// Ordenes de cada columna, en el orden en que se muestran: [direccion, rotulo].
const A_Z = [
  ['asc', 'AZ'],
  ['desc', 'ZA'],
];
const DEL_PROCESO = [
  ['asc', 'PROCESS'],
  ['desc', 'PROCESS_REVERSE'],
];
const ORDENES = {
  cliente: A_Z,
  radicado: [
    ['desc', 'NEWEST'],
    ['asc', 'OLDEST'],
  ],
  motivo: A_Z,
  etapa: DEL_PROCESO,
  garantia: DEL_PROCESO,
  vencimiento: [
    ['asc', 'DUE_FIRST'],
    ['desc', 'DUE_LAST'],
  ],
  responsable: A_Z,
};

const direccionActiva = computed(() =>
  props.orden.sort === props.columna ? props.orden.direction : ''
);

const opcionesOrden = computed(() => {
  const opciones = ORDENES[props.columna].map(([value, rotulo]) => ({
    value,
    label: t(`TICKETS.INBOX.SORT.${rotulo}`),
    count: null,
  }));
  if (direccionActiva.value)
    opciones.push({ value: '', label: t('TICKETS.INBOX.SORT.CLEAR') });
  return opciones;
});

const icono = computed(
  () =>
    ({ asc: 'i-lucide-arrow-up', desc: 'i-lucide-arrow-down' })[
      direccionActiva.value
    ] || 'i-lucide-chevron-down'
);

const ordenar = direccion => {
  cerrar();
  emit('ordenar', direccion);
};
</script>

<template>
  <div v-on-clickaway="cerrar" class="relative inline-flex">
    <button
      type="button"
      class="inline-flex items-center gap-1 -mx-1 px-1 py-0.5 font-medium rounded-md hover:bg-n-alpha-2 hover:text-n-slate-12"
      :class="direccionActiva || activos ? 'text-n-slate-12' : ''"
      :aria-label="t('TICKETS.INBOX.SORT.ARIA', { column: label })"
      :aria-expanded="abierto"
      @click="abierto = !abierto"
    >
      {{ label }}
      <Icon
        :icon="icono"
        class="size-3.5 shrink-0"
        :class="direccionActiva ? 'text-n-blue-11' : 'text-n-slate-9'"
      />
      <span
        v-if="activos"
        class="flex items-center justify-center h-4 px-1 text-xs font-medium rounded-full min-w-4 tabular-nums bg-n-blue-3 text-n-blue-11"
      >
        {{ activos }}
      </span>
    </button>
    <PanelFiltro v-if="abierto" :al-final="alinearFinal" class="font-normal">
      <ListaOpciones
        :opciones="opcionesOrden"
        :seleccionado="direccionActiva"
        :titulo="t('TICKETS.INBOX.SORT.TITLE')"
        @elegir="ordenar"
      />
      <div class="h-px my-1 bg-n-weak" />
      <p
        class="px-2 pt-1 pb-1 mb-0 text-xs font-medium tracking-wide uppercase text-n-slate-11"
      >
        {{ t('TICKETS.INBOX.SORT.FILTER') }}
      </p>
      <slot :cerrar="cerrar" />
    </PanelFiltro>
  </div>
</template>
