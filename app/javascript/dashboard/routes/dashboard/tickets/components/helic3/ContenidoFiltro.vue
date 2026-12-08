<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ListaOpciones from './ListaOpciones.vue';
import { atajosFecha } from '../../composables/helic3/useRotulosFiltros';

// BAN-09/BAN-10: lo que se elige dentro de un filtro de la bandeja. Lo usan el
// boton de la barra y el menu de la columna, asi que el filtro es el mismo en
// los dos: cambiarlo en uno lo cambia en el otro. No toca los filtros: emite
// `cambiar` con los parametros nuevos y `listo` cuando la eleccion cierra el
// desplegable.
const props = defineProps({
  // filtro de la barra: categoria_id, garantia, radicada, assignee_id, q...
  clave: { type: String, required: true },
  filtros: { type: Object, required: true },
  // listas de useRotulosFiltros: { clave: [{ value, label, count }] }
  listas: { type: Object, required: true },
  // casos asignados al usuario actual (BAN-07), null si aun no llega
  conteoMios: { type: Number, default: null },
  // titulo de la seccion en el menu de columna; la barra no lo usa
  titulo: { type: String, default: '' },
  placeholder: { type: String, default: '' },
});

const emit = defineEmits(['cambiar', 'listo']);
const { t } = useI18n();

const MIOS = 'mine';

const elegir = cambios => {
  emit('cambiar', cambios);
  emit('listo');
};

// Filtros de lista simple: catalogo con «Todas/Todos» primero.
const LISTAS = {
  categoria_id: { todos: 'ALL_CATEGORIES' },
  tipo_id: { todos: 'ALL_TYPES' },
  motivo_pqr_id: { todos: 'ALL_MOTIVES', buscador: true },
  etapa_id: { todos: 'ALL_STAGES' },
  ciudad: { todos: 'ALL_CITIES', buscador: true },
};
const lista = computed(() => LISTAS[props.clave]);

const elegirDeLista = valor => elegir({ [props.clave]: valor });

// Vencimiento: estado del plazo y «Vence entre» (fecha limite de respuesta).
// vencidas=true es el alias viejo de plazo=vencida; elegir un plazo lo quita.
const plazoElegido = computed(
  () => props.filtros.plazo || (props.filtros.vencidas ? 'vencida' : '')
);
const elegirPlazo = valor => elegir({ plazo: valor, vencidas: false });

// Rejilla 2×2: Todas | En proceso / Finalizadas | Sin garantía, sin conteo.
const estadosGarantia = computed(() => [
  { value: '', label: t('TICKETS.INBOX.WARRANTY_FILTER.ALL') },
  ...props.listas.garantia_estado.filter(op => op.value !== 'con_garantia'),
]);
// «Sin garantía» y un proceso se excluyen (un proceso implica garantía).
const elegirEstadoGarantia = valor => {
  const cambios = { garantia_estado: valor };
  if (valor === 'sin_garantia') cambios.garantia_proceso_id = '';
  emit('cambiar', cambios);
};
const elegirProcesoGarantia = valor => {
  const cambios = { garantia_proceso_id: valor };
  if (valor !== '' && props.filtros.garantia_estado === 'sin_garantia')
    cambios.garantia_estado = '';
  elegir(cambios);
};

const responsables = computed(() => [
  {
    value: MIOS,
    label: t('TICKETS.INBOX.FILTERS.MINE'),
    count: props.conteoMios,
  },
  ...props.listas.assignee_id,
]);
const responsableElegido = computed(() =>
  props.filtros.mine ? MIOS : props.filtros.assignee_id
);
const elegirResponsable = valor =>
  elegir(
    valor === MIOS
      ? { mine: true, assignee_id: '' }
      : { mine: false, assignee_id: valor }
  );

const atajos = computed(() =>
  atajosFecha().map(a => ({
    value: a.clave,
    label: t(`TICKETS.INBOX.DATES.${a.clave}`),
    count: null,
    ...a,
  }))
);
const atajoElegido = computed(
  () =>
    atajos.value.find(
      a =>
        a.desde === props.filtros.radicada_desde &&
        a.hasta === props.filtros.radicada_hasta
    )?.value || ''
);
const elegirAtajo = clave => {
  const atajo = atajos.value.find(a => a.value === clave);
  elegir({
    radicada_desde: atajo?.desde || '',
    radicada_hasta: atajo?.hasta || '',
  });
};

const CLASE_TITULO =
  'px-2 pt-1 pb-1 mb-0 text-xs font-medium tracking-wide uppercase text-n-slate-11';
const CLASE_CAMPO =
  'h-8 px-2 text-sm border-none rounded-lg reset-base bg-n-alpha-black2 dark:bg-n-solid-1 text-n-slate-12';
</script>

<template>
  <ListaOpciones
    v-if="lista"
    :opciones="listas[clave]"
    :seleccionado="filtros[clave]"
    :todos="t(`TICKETS.INBOX.FILTERS.${lista.todos}`)"
    :titulo="titulo"
    :buscador="lista.buscador"
    @elegir="elegirDeLista"
  />
  <div v-else-if="clave === 'garantia'" class="flex flex-col gap-1">
    <p :class="CLASE_TITULO">{{ t('TICKETS.INBOX.WARRANTY_FILTER.STATE') }}</p>
    <div class="grid grid-cols-2 gap-0.5">
      <button
        v-for="estado in estadosGarantia"
        :key="estado.value || 'todas'"
        type="button"
        class="flex items-center h-8 gap-2 px-2 text-sm rounded-lg hover:bg-n-alpha-1 text-start"
        :class="
          filtros.garantia_estado === estado.value
            ? 'text-n-blue-11 bg-n-alpha-1 font-medium'
            : 'text-n-slate-12'
        "
        :aria-pressed="filtros.garantia_estado === estado.value"
        @click="elegirEstadoGarantia(estado.value)"
      >
        <span class="flex-1 truncate">{{ estado.label }}</span>
        <Icon
          v-if="filtros.garantia_estado === estado.value"
          icon="i-lucide-check"
          class="size-4 shrink-0"
        />
      </button>
    </div>
    <div class="h-px my-1 bg-n-weak" />
    <ListaOpciones
      :opciones="listas.garantia_proceso_id"
      :seleccionado="filtros.garantia_proceso_id"
      :todos="t('TICKETS.INBOX.WARRANTY_FILTER.ALL_PROCESSES')"
      :titulo="t('TICKETS.INBOX.WARRANTY_FILTER.PROCESS')"
      @elegir="elegirProcesoGarantia"
    />
  </div>
  <div v-else-if="clave === 'plazo'" class="flex flex-col gap-1">
    <ListaOpciones
      :opciones="listas.plazo"
      :seleccionado="plazoElegido"
      :todos="t('TICKETS.INBOX.FILTERS.ALL_DEADLINES')"
      :titulo="t('TICKETS.INBOX.SORT.SECTIONS.DEADLINE')"
      @elegir="elegirPlazo"
    />
    <div class="h-px my-1 bg-n-weak" />
    <p :class="CLASE_TITULO">{{ t('TICKETS.INBOX.DEADLINE.DUE_BETWEEN') }}</p>
    <div class="grid grid-cols-2 gap-2 px-2 pb-1">
      <label class="flex flex-col gap-1 text-xs text-n-slate-11">
        {{ t('TICKETS.INBOX.DATES.FROM') }}
        <input
          type="date"
          :value="filtros.vence_desde"
          :max="filtros.vence_hasta || undefined"
          :class="CLASE_CAMPO"
          @change="emit('cambiar', { vence_desde: $event.target.value })"
        />
      </label>
      <label class="flex flex-col gap-1 text-xs text-n-slate-11">
        {{ t('TICKETS.INBOX.DATES.TO') }}
        <input
          type="date"
          :value="filtros.vence_hasta"
          :min="filtros.vence_desde || undefined"
          :class="CLASE_CAMPO"
          @change="emit('cambiar', { vence_hasta: $event.target.value })"
        />
      </label>
    </div>
  </div>
  <div v-else-if="clave === 'radicada'" class="flex flex-col gap-1">
    <ListaOpciones
      :opciones="atajos"
      :seleccionado="atajoElegido"
      @elegir="elegirAtajo"
    />
    <div class="h-px my-1 bg-n-weak" />
    <div class="grid grid-cols-2 gap-2 px-2 pb-1">
      <label class="flex flex-col gap-1 text-xs text-n-slate-11">
        {{ t('TICKETS.INBOX.DATES.FROM') }}
        <input
          type="date"
          :value="filtros.radicada_desde"
          :max="filtros.radicada_hasta || undefined"
          :class="CLASE_CAMPO"
          @change="emit('cambiar', { radicada_desde: $event.target.value })"
        />
      </label>
      <label class="flex flex-col gap-1 text-xs text-n-slate-11">
        {{ t('TICKETS.INBOX.DATES.TO') }}
        <input
          type="date"
          :value="filtros.radicada_hasta"
          :min="filtros.radicada_desde || undefined"
          :class="CLASE_CAMPO"
          @change="emit('cambiar', { radicada_hasta: $event.target.value })"
        />
      </label>
    </div>
  </div>
  <ListaOpciones
    v-else-if="clave === 'assignee_id'"
    :opciones="responsables"
    :seleccionado="responsableElegido"
    :todos="t('TICKETS.INBOX.FILTERS.ALL_ASSIGNEES')"
    :titulo="titulo"
    buscador
    @elegir="elegirResponsable"
  />
  <label v-else-if="clave === 'q'" class="flex flex-col">
    <span v-if="titulo" :class="CLASE_TITULO">
      {{ titulo }}
    </span>
    <input
      type="search"
      :value="filtros.q"
      :placeholder="placeholder || t('TICKETS.INBOX.FILTERS.SEARCH')"
      class="w-full"
      :class="CLASE_CAMPO"
      @input="emit('cambiar', { q: $event.target.value })"
    />
  </label>
</template>
