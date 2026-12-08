<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import FiltroChip from './FiltroChip.vue';
import PanelFiltro from './PanelFiltro.vue';
import ContenidoFiltro from './ContenidoFiltro.vue';

// BAN-09: barra de filtros de la bandeja (Propuesta A) en cuatro grupos: Caso,
// Proceso, Plazo y Personas. Cada boton es un FiltroChip que abre su filtro
// debajo; elegir aplica el filtro y cierra. La barra no cambia los filtros: emite
// `cambiar` con los parametros nuevos y `quitar` con el filtro a limpiar.
defineProps({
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
  <div class="flex flex-wrap items-center gap-x-3 gap-y-2">
    <template v-for="(grupo, indice) in GRUPOS" :key="grupo.clave">
      <span v-if="indice" class="w-px h-5 bg-n-weak" aria-hidden="true" />
      <div
        class="flex items-center gap-1.5"
        role="group"
        :aria-label="grupo.rotulo"
      >
        <span
          class="text-[0.6875rem] font-medium tracking-wider uppercase text-n-slate-10 me-0.5"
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
              <ContenidoFiltro
                :clave="clave"
                :filtros="filtros"
                :listas="listas"
                :conteo-mios="conteoMios"
                @cambiar="cambios => emit('cambiar', cambios)"
                @listo="cerrar"
              />
            </PanelFiltro>
          </template>
        </FiltroChip>
      </div>
    </template>
    <!-- BAN-11: «Más filtros» va al final de la barra, a la derecha -->
    <div v-if="$slots.default" class="ms-auto">
      <slot />
    </div>
  </div>
</template>
