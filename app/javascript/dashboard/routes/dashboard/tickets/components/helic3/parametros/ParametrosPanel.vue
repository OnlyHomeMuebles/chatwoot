<script setup>
import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Interruptor from '../Interruptor.vue';
import { normalizar } from '../texto';
import {
  AUTONOMIAS,
  agrupar,
  autonomiaDe,
  controlDe,
  esVerdadero,
  problemaDe,
  unidadVisible,
} from './configuracion';

// Parametros por grupos (ADM-06): nombre, explicacion y un control segun su tipo.
// Se editan varios y se guardan juntos; lo pendiente lo guarda la pagina
// (useEdicionParametros).
const props = defineProps({
  parametros: { type: Array, required: true },
  ediciones: { type: Object, required: true },
  causas: { type: Object, required: true },
  editable: { type: Boolean, default: false },
  guardando: { type: Boolean, default: false },
});

const emit = defineEmits(['editar', 'cancelar', 'guardar']);

const { t } = useI18n();

const COLUMNAS =
  'md:grid md:grid-cols-[minmax(0,25fr)_minmax(0,42fr)_minmax(0,33fr)] md:gap-x-4';

const busqueda = ref('');
const plegados = reactive({});

const valorDe = ({ id, valor }) => props.ediciones[id] ?? valor;
const estaPendiente = ({ id }) => id in props.ediciones;

const unidadDe = parametro => {
  const unidad = unidadVisible(parametro);
  return unidad
    ? t(
        `TICKETS.ADMIN.PARAMS.UNITS.${unidad.toUpperCase()}`,
        Number(valorDe(parametro)) || 0
      )
    : '';
};

const grupos = computed(() =>
  agrupar(props.parametros).map(grupo => ({
    ...grupo,
    titulo: t(`TICKETS.ADMIN.PARAMS.GROUPS.${grupo.id}.TITLE`),
    descripcion: t(`TICKETS.ADMIN.PARAMS.GROUPS.${grupo.id}.DESC`),
  }))
);

const visibles = computed(() => {
  const buscado = normalizar(busqueda.value.trim());
  const coincide = textos => textos.some(x => normalizar(x).includes(buscado));
  return grupos.value
    .map(grupo => ({
      ...grupo,
      items: coincide([grupo.titulo])
        ? grupo.items
        : grupo.items.filter(p =>
            coincide([p.etiqueta, p.descripcion, p.clave, unidadDe(p)])
          ),
    }))
    .filter(grupo => grupo.items.length);
});

// Al buscar se abre todo: un resultado dentro de un grupo plegado no se veria.
const estaAbierto = id => !!busqueda.value.trim() || !plegados[id];

const opcionesAutonomia = computed(() =>
  AUTONOMIAS.map(value => ({
    value,
    label: t(`TICKETS.ADMIN.PARAMS.AUTONOMY.${value.toUpperCase()}`),
  }))
);

const avisoDe = parametro => {
  if (!estaPendiente(parametro)) return '';
  const problema = problemaDe(parametro, valorDe(parametro));
  return problema
    ? t(`TICKETS.ADMIN.PARAMS.INVALID.${problema}`)
    : props.causas[parametro.id] || '';
};
const tipoMensaje = parametro => (avisoDe(parametro) ? 'error' : 'info');

const pendientes = computed(() => props.parametros.filter(estaPendiente));
const puedeGuardar = computed(
  () =>
    pendientes.value.length > 0 &&
    pendientes.value.every(p => !problemaDe(p, valorDe(p)))
);
</script>

<template>
  <div class="flex flex-col gap-4">
    <label
      class="flex items-center gap-2 px-3 border rounded-lg border-n-weak bg-n-surface-1 focus-within:border-n-blue-9"
    >
      <span class="i-lucide-search size-4 shrink-0 text-n-slate-10" />
      <input
        v-model="busqueda"
        type="search"
        class="w-full h-9 !p-0 !m-0 text-sm !bg-transparent !outline-none reset-base text-n-slate-12 placeholder:text-n-slate-10"
        :placeholder="t('TICKETS.ADMIN.PARAMS.SEARCH')"
        :aria-label="t('TICKETS.ADMIN.PARAMS.SEARCH')"
      />
    </label>

    <section
      v-for="grupo in visibles"
      :key="grupo.id"
      class="border rounded-lg border-n-weak bg-n-solid-1"
    >
      <button
        type="button"
        class="flex items-center w-full gap-3 px-5 py-4 rounded-lg text-start"
        :aria-expanded="estaAbierto(grupo.id)"
        @click="plegados[grupo.id] = !plegados[grupo.id]"
      >
        <span
          class="grid rounded-lg size-10 place-content-center shrink-0 bg-n-blue-3 text-n-blue-11"
        >
          <span :class="grupo.icono" class="size-4" />
        </span>
        <span class="flex flex-col flex-1 min-w-0 gap-0.5">
          <span class="text-base font-semibold text-n-slate-12">
            {{ grupo.titulo }}
          </span>
          <span class="text-sm text-n-slate-11">{{ grupo.descripcion }}</span>
        </span>
        <span
          class="transition-transform i-lucide-chevron-down size-4 shrink-0 text-n-slate-11"
          :class="estaAbierto(grupo.id) ? 'rotate-180' : ''"
        />
      </button>

      <div v-if="estaAbierto(grupo.id)">
        <div
          class="hidden px-5 py-2 text-xs font-semibold border-y border-n-weak bg-n-background text-n-slate-11"
          :class="COLUMNAS"
        >
          <span>{{ t('TICKETS.ADMIN.PARAMS.COLUMNS.NAME') }}</span>
          <span>{{ t('TICKETS.ADMIN.PARAMS.COLUMNS.PURPOSE') }}</span>
          <span>{{ t('TICKETS.ADMIN.PARAMS.COLUMNS.VALUE') }}</span>
        </div>
        <div
          v-for="parametro in grupo.items"
          :key="parametro.id"
          :data-clave="parametro.clave"
          class="flex flex-col gap-2 py-3.5 mx-5 border-t border-n-weak md:items-center md:[&:nth-child(2)]:border-t-0"
          :class="COLUMNAS"
        >
          <span class="flex items-center gap-2">
            <label
              :for="`parametro-${parametro.id}`"
              class="mb-0 text-sm font-semibold text-n-slate-12"
            >
              {{ parametro.etiqueta }}
            </label>
            <span
              v-if="estaPendiente(parametro)"
              v-tooltip.top="t('TICKETS.ADMIN.PARAMS.UNSAVED_HINT')"
              role="img"
              class="rounded-full size-1.5 shrink-0 bg-n-amber-9"
              :aria-label="t('TICKETS.ADMIN.PARAMS.UNSAVED_HINT')"
            />
          </span>
          <span class="text-sm text-n-slate-11">
            {{ parametro.descripcion }}
          </span>
          <div class="flex flex-col gap-1">
            <Interruptor
              v-if="controlDe(parametro) === 'interruptor'"
              :model-value="esVerdadero(valorDe(parametro))"
              :label="parametro.etiqueta"
              :disabled="!editable"
              @update:model-value="emit('editar', parametro, String($event))"
            />
            <Select
              v-else-if="controlDe(parametro) === 'autonomia'"
              :model-value="autonomiaDe(valorDe(parametro))"
              :options="opcionesAutonomia"
              :aria-label="parametro.etiqueta"
              :disabled="!editable"
              class="!w-full [&>select]:w-full"
              @update:model-value="emit('editar', parametro, $event)"
            />
            <TextArea
              v-else-if="controlDe(parametro) === 'area'"
              :id="`parametro-${parametro.id}`"
              :model-value="valorDe(parametro)"
              :message-type="tipoMensaje(parametro)"
              :disabled="!editable"
              custom-text-area-class="min-h-20 resize-y"
              custom-text-area-wrapper-class="!bg-n-surface-1"
              resize
              @update:model-value="emit('editar', parametro, $event)"
            />
            <div v-else class="flex items-center gap-3 text-sm text-n-slate-12">
              <div
                :class="
                  controlDe(parametro) === 'numero' ? 'w-24 shrink-0' : 'w-full'
                "
              >
                <Input
                  :id="`parametro-${parametro.id}`"
                  :model-value="valorDe(parametro)"
                  :message-type="tipoMensaje(parametro)"
                  :inputmode="
                    controlDe(parametro) === 'numero' ? 'numeric' : undefined
                  "
                  :disabled="!editable"
                  custom-input-class="!bg-n-surface-1"
                  @update:model-value="emit('editar', parametro, $event)"
                />
              </div>
              <span v-if="unidadDe(parametro)">{{ unidadDe(parametro) }}</span>
            </div>
            <p
              v-if="avisoDe(parametro)"
              role="alert"
              class="mb-0 text-xs text-n-ruby-11"
            >
              {{ avisoDe(parametro) }}
            </p>
          </div>
        </div>
      </div>
    </section>

    <p
      v-if="!visibles.length"
      class="p-8 mb-0 text-sm text-center border rounded-lg border-n-weak text-n-slate-11"
    >
      {{ t('TICKETS.ADMIN.TABLE.NO_RESULTS') }}
    </p>

    <!-- En movil el contador va arriba a la derecha: abajo a la izquierda lo tapa
         el boton flotante del menu -->
    <div
      v-if="editable"
      class="sticky -bottom-4 z-10 flex flex-wrap items-center justify-end gap-2 px-5 py-3 border rounded-lg shadow-sm border-n-weak bg-n-solid-1"
    >
      <p
        class="mb-0 text-sm basis-full text-end md:flex-1 md:text-start"
        :class="pendientes.length ? 'text-n-amber-11' : 'text-n-slate-11'"
        aria-live="polite"
      >
        {{
          pendientes.length
            ? t('TICKETS.ADMIN.PARAMS.UNSAVED', { n: pendientes.length })
            : t('TICKETS.ADMIN.PARAMS.NO_CHANGES')
        }}
      </p>
      <Button
        data-testid="btn-cancelar"
        color="slate"
        variant="outline"
        :label="t('TICKETS.ADMIN.FORM.CANCEL')"
        :disabled="!pendientes.length || guardando"
        @click="emit('cancelar')"
      />
      <Button
        data-testid="btn-guardar"
        :label="t('TICKETS.ADMIN.FORM.SAVE_CHANGES')"
        :disabled="!puedeGuardar || guardando"
        :is-loading="guardando"
        @click="emit('guardar')"
      />
    </div>
  </div>
</template>
