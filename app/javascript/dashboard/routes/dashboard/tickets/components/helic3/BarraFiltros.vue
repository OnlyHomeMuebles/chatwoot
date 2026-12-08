<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import FiltroChip from './FiltroChip.vue';
import PanelFiltro from './PanelFiltro.vue';
import ListaOpciones from './ListaOpciones.vue';
import { atajosFecha } from '../../composables/helic3/useRotulosFiltros';

// BAN-09: barra de filtros de la bandeja (Propuesta A) en cuatro grupos: Caso,
// Proceso, Plazo y Personas. Cada boton es un FiltroChip que abre su lista
// debajo; elegir aplica el filtro y cierra. La barra no cambia los filtros: emite
// `cambiar` con los parametros nuevos y `quitar` con el filtro a limpiar.
const props = defineProps({
  filtros: { type: Object, required: true },
  // listas de useRotulosFiltros: { clave: [{ value, label, count }] }
  listas: { type: Object, required: true },
  // resumen(clave) de useRotulosFiltros
  resumen: { type: Function, required: true },
  // casos asignados al usuario actual (BAN-07), null si aun no llega
  conteoMios: { type: Number, default: null },
});

const emit = defineEmits(['cambiar', 'quitar']);
const { t } = useI18n();

const MIOS = 'mine';

const elegir = (cambios, cerrar) => {
  emit('cambiar', cambios);
  cerrar();
};

// Las listas fijas usan los valores de su catalogo; la barra solo arma las que
// tienen opciones propias.
const estadosGarantia = computed(() =>
  props.listas.garantia_estado.filter(op => op.value !== 'con_garantia')
);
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
const elegirResponsable = (valor, cerrar) =>
  elegir(
    valor === MIOS
      ? { mine: true, assignee_id: '' }
      : { mine: false, assignee_id: valor },
    cerrar
  );

// «Sin garantía» y un proceso se excluyen (un proceso implica garantía).
const elegirEstadoGarantia = valor => {
  const cambios = { garantia_estado: valor };
  if (valor === 'sin_garantia') cambios.garantia_proceso_id = '';
  emit('cambiar', cambios);
};
const elegirProcesoGarantia = (valor, cerrar) => {
  const cambios = { garantia_proceso_id: valor };
  if (valor !== '' && props.filtros.garantia_estado === 'sin_garantia')
    cambios.garantia_estado = '';
  elegir(cambios, cerrar);
};

const plazoElegido = computed(
  () => props.filtros.plazo || (props.filtros.vencidas ? 'vencida' : '')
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
const elegirAtajo = (clave, cerrar) => {
  const atajo = atajos.value.find(a => a.value === clave);
  elegir(
    {
      radicada_desde: atajo?.desde || '',
      radicada_hasta: atajo?.hasta || '',
    },
    cerrar
  );
};

const GRUPOS = computed(() => [
  {
    clave: 'caso',
    rotulo: t('TICKETS.INBOX.GROUPS.CASE'),
    filtros: ['categoria_id', 'tipo_id', 'motivo_pqr_id'],
  },
  {
    clave: 'proceso',
    rotulo: t('TICKETS.INBOX.GROUPS.PROCESS'),
    filtros: ['etapa_id', 'garantia'],
  },
  {
    clave: 'plazo',
    rotulo: t('TICKETS.INBOX.GROUPS.DEADLINE'),
    filtros: ['plazo', 'radicada'],
  },
  {
    clave: 'personas',
    rotulo: t('TICKETS.INBOX.GROUPS.PEOPLE'),
    filtros: ['assignee_id', 'ciudad'],
  },
]);

// Filtros de lista simple: catalogo con «Todas/Todos» primero.
const LISTAS = {
  categoria_id: { todos: 'ALL_CATEGORIES' },
  tipo_id: { todos: 'ALL_TYPES' },
  motivo_pqr_id: { todos: 'ALL_MOTIVES', buscador: true },
  etapa_id: { todos: 'ALL_STAGES' },
  plazo: { todos: 'ALL_DEADLINES' },
  ciudad: { todos: 'ALL_CITIES', buscador: true },
};
const NOMBRES = {
  categoria_id: 'CATEGORY',
  tipo_id: 'TYPE',
  motivo_pqr_id: 'MOTIVE',
  etapa_id: 'STAGE',
  garantia: 'WARRANTY',
  plazo: 'DEADLINE',
  radicada: 'FILED_DATE',
  assignee_id: 'ASSIGNEE',
  ciudad: 'CITY',
};
</script>

<template>
  <div class="flex flex-wrap items-center gap-x-4 gap-y-2">
    <template v-for="(grupo, indice) in GRUPOS" :key="grupo.clave">
      <span v-if="indice" class="w-px h-5 bg-n-weak" aria-hidden="true" />
      <div
        class="flex items-center gap-2"
        role="group"
        :aria-label="grupo.rotulo"
      >
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
        >
          {{ grupo.rotulo }}
        </span>
        <FiltroChip
          v-for="clave in grupo.filtros"
          :key="clave"
          :label="t(`TICKETS.INBOX.FILTERS.${NOMBRES[clave]}`)"
          :resumen="resumen(clave)"
          @limpiar="emit('quitar', clave)"
        >
          <template #default="{ cerrar }">
            <PanelFiltro>
              <ListaOpciones
                v-if="LISTAS[clave]"
                :opciones="listas[clave]"
                :seleccionado="
                  clave === 'plazo' ? plazoElegido : filtros[clave]
                "
                :todos="t(`TICKETS.INBOX.FILTERS.${LISTAS[clave].todos}`)"
                :buscador="LISTAS[clave].buscador"
                @elegir="
                  valor =>
                    elegir(
                      clave === 'plazo'
                        ? { plazo: valor, vencidas: false }
                        : { [clave]: valor },
                      cerrar
                    )
                "
              />
              <template v-else-if="clave === 'garantia'">
                <ListaOpciones
                  :opciones="estadosGarantia"
                  :seleccionado="filtros.garantia_estado"
                  :todos="t('TICKETS.INBOX.WARRANTY_FILTER.ALL')"
                  :titulo="t('TICKETS.INBOX.WARRANTY_FILTER.STATE')"
                  @elegir="elegirEstadoGarantia"
                />
                <div class="h-px my-1 bg-n-weak" />
                <ListaOpciones
                  :opciones="listas.garantia_proceso_id"
                  :seleccionado="filtros.garantia_proceso_id"
                  :todos="t('TICKETS.INBOX.WARRANTY_FILTER.ALL_PROCESSES')"
                  :titulo="t('TICKETS.INBOX.WARRANTY_FILTER.PROCESS')"
                  @elegir="valor => elegirProcesoGarantia(valor, cerrar)"
                />
              </template>
              <template v-else-if="clave === 'radicada'">
                <ListaOpciones
                  :opciones="atajos"
                  :seleccionado="atajoElegido"
                  @elegir="valor => elegirAtajo(valor, cerrar)"
                />
                <div class="h-px my-1 bg-n-weak" />
                <div class="grid grid-cols-2 gap-2 px-2 pb-1">
                  <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                    {{ t('TICKETS.INBOX.DATES.FROM') }}
                    <input
                      type="date"
                      :value="filtros.radicada_desde"
                      :max="filtros.radicada_hasta || undefined"
                      class="h-8 px-2 text-sm border-none rounded-lg reset-base bg-n-alpha-black2 dark:bg-n-solid-1 text-n-slate-12"
                      @change="
                        emit('cambiar', { radicada_desde: $event.target.value })
                      "
                    />
                  </label>
                  <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                    {{ t('TICKETS.INBOX.DATES.TO') }}
                    <input
                      type="date"
                      :value="filtros.radicada_hasta"
                      :min="filtros.radicada_desde || undefined"
                      class="h-8 px-2 text-sm border-none rounded-lg reset-base bg-n-alpha-black2 dark:bg-n-solid-1 text-n-slate-12"
                      @change="
                        emit('cambiar', { radicada_hasta: $event.target.value })
                      "
                    />
                  </label>
                </div>
              </template>
              <ListaOpciones
                v-else-if="clave === 'assignee_id'"
                :opciones="responsables"
                :seleccionado="responsableElegido"
                :todos="t('TICKETS.INBOX.FILTERS.ALL_ASSIGNEES')"
                buscador
                @elegir="valor => elegirResponsable(valor, cerrar)"
              />
            </PanelFiltro>
          </template>
        </FiltroChip>
      </div>
    </template>
  </div>
</template>
