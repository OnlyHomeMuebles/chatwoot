<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import PanelFiltro from './PanelFiltro.vue';
import ListaOpciones from './ListaOpciones.vue';
import { columnaDeOrden } from '../../composables/helic3/useFiltrosBandeja';

// BAN-10: menu propio de cada columna de la bandeja. Arriba, «Ordenar» con los
// dos ordenes de la columna con su nombre («A → Z», «Vence primero»...); en el
// medio, las secciones de la columna (buscar y su filtro, el mismo de la barra,
// por el slot); abajo, «Quitar orden» y una pista del tipo de dato. El orden lo
// resuelve el servidor: se emite la clave de orden y 'asc', 'desc' o '' (el
// orden por defecto, BAN-06). Se cierra al elegir, con Esc o con un clic afuera.
const props = defineProps({
  label: { type: String, required: true },
  // clave de orden que entiende el backend
  columna: { type: String, required: true },
  // orden que se ve en la bandeja (el pedido o el por defecto): { sort, direction }
  orden: { type: Object, default: () => ({ sort: '', direction: '' }) },
  // hay un orden pedido (no el por defecto) que se puede quitar
  ordenado: { type: Boolean, default: false },
  // filtros activos de la columna (se ven como numero en la cabecera)
  activos: { type: Number, default: 0 },
  // tipo de dato de la columna, al pie del menu
  pista: { type: String, default: '' },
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

// Ordenes de cada columna, en el orden en que se muestran: [direccion, rotulo,
// clave de orden si no es la de la columna]. Motivo y Responsable tambien
// ordenan por cuantos casos de la cuenta comparten el valor.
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
  motivo: [
    ['desc', 'MOST_FREQUENT', 'motivo_frecuencia'],
    ['asc', 'AZ'],
  ],
  etapa: DEL_PROCESO,
  garantia: DEL_PROCESO,
  vencimiento: [
    ['asc', 'DUE_FIRST'],
    ['desc', 'DUE_LAST'],
  ],
  responsable: [
    ['asc', 'AZ'],
    ['desc', 'MOST_CASES', 'responsable_frecuencia'],
  ],
};
const FLECHAS = { asc: 'i-lucide-arrow-up', desc: 'i-lucide-arrow-down' };
// Las columnas que siguen el proceso ordenan «hacia adelante» o «hacia atras».
const FLECHAS_PROCESO = {
  asc: 'i-lucide-arrow-right',
  desc: 'i-lucide-arrow-left',
};

const ordenDeColumna = computed(
  () => columnaDeOrden(props.orden.sort) === props.columna
);
const direccionActiva = computed(() =>
  ordenDeColumna.value ? props.orden.direction : ''
);

// Cada opcion se identifica como «clave:direccion».
const opcionesOrden = computed(() => {
  const flechas =
    ORDENES[props.columna] === DEL_PROCESO ? FLECHAS_PROCESO : FLECHAS;
  return ORDENES[props.columna].map(
    ([direccion, rotulo, sort = props.columna]) => ({
      value: `${sort}:${direccion}`,
      label: t(`TICKETS.INBOX.SORT.${rotulo}`),
      count: null,
      icono: flechas[direccion],
    })
  );
});
const ordenElegido = computed(() =>
  ordenDeColumna.value ? `${props.orden.sort}:${props.orden.direction}` : ''
);

const ordenar = (sort, direccion) => {
  cerrar();
  emit('ordenar', sort, direccion);
};
const elegirOrden = valor => ordenar(...valor.split(':'));
</script>

<template>
  <div v-on-clickaway="cerrar" class="relative inline-flex">
    <button
      type="button"
      class="inline-flex items-center gap-1 -mx-1.5 px-1.5 py-0.5 font-medium rounded-md whitespace-nowrap"
      :class="
        direccionActiva
          ? 'bg-n-blue-3 text-n-blue-11'
          : [
              'hover:bg-n-alpha-2 hover:text-n-slate-12',
              activos ? 'text-n-slate-12' : '',
            ]
      "
      :aria-label="t('TICKETS.INBOX.SORT.ARIA', { column: label })"
      :aria-expanded="abierto"
      @click="abierto = !abierto"
    >
      {{ label }}
      <Icon
        :icon="FLECHAS[direccionActiva] || 'i-lucide-arrow-up-down'"
        class="size-3.5 shrink-0"
        :class="direccionActiva ? '' : 'text-n-slate-9'"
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
        :seleccionado="ordenElegido"
        :titulo="t('TICKETS.INBOX.SORT.TITLE')"
        @elegir="elegirOrden"
      />
      <div v-if="$slots.default" class="h-px my-1 bg-n-weak" />
      <slot :cerrar="cerrar" />
      <div
        class="sticky flex items-center justify-between gap-3 px-4 py-2 mt-1 -mx-2 -mb-2 border-t -bottom-2 shrink-0 rounded-b-xl border-n-weak bg-n-solid-2"
      >
        <button
          type="button"
          class="text-xs font-medium disabled:cursor-default disabled:text-n-slate-9 text-n-blue-11 enabled:hover:underline"
          :disabled="!(ordenado && ordenDeColumna)"
          @click="ordenar(columna, '')"
        >
          {{ t('TICKETS.INBOX.SORT.CLEAR') }}
        </button>
        <span v-if="pista" class="text-xs text-n-slate-10">{{ pista }}</span>
      </div>
    </PanelFiltro>
  </div>
</template>
