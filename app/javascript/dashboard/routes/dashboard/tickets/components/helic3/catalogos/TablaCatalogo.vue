<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Interruptor from '../Interruptor.vue';
import { normalizar } from '../texto';
import { CAMPOS, esFemenino } from './configuracion';

// Tabla de lectura de un catalogo (ADM-05), con busqueda y filtro de estado. Lo
// unico que se cambia en la fila es Reporte SIC; crear y editar van en el modal.
// La pagina la monta con :key por catalogo: al cambiar, busqueda y filtro arrancan
// limpios.
const props = defineProps({
  tipo: { type: String, required: true },
  registros: { type: Array, required: true },
  categorias: { type: Array, default: () => [] },
  procesos: { type: Array, default: () => [] },
  editable: { type: Boolean, default: false },
});

const emit = defineEmits([
  'crear',
  'editar',
  'borrar',
  'alternarActivo',
  'alternarSic',
]);

const { t } = useI18n();

const VACIO = '—';
// Por debajo de 768 px cada fila es una tarjeta y cada celda lleva su rotulo.
const CELDA =
  'flex items-center justify-between gap-2 px-2 py-1.5 md:table-cell md:px-3 xl:px-4 md:py-3';
// Las acciones quedan a la vista aunque la tabla se desplace en pantallas medianas.
const FIJA =
  'md:sticky md:end-0 md:bg-n-solid-1 md:border-s xl:border-s-0 border-n-weak';
const ROTULO = 'text-xs font-medium md:hidden text-n-slate-10';
const ESTADOS = { activos: true, inactivos: false };

const busqueda = ref('');
const estado = ref('');

const opcionesEstado = computed(() => [
  { value: '', label: t('TICKETS.ADMIN.TABLE.STATUS_ALL') },
  { value: 'activos', label: t('TICKETS.ADMIN.TABLE.STATUS_ACTIVE') },
  { value: 'inactivos', label: t('TICKETS.ADMIN.TABLE.STATUS_INACTIVE') },
]);

const visibles = computed(() => {
  const termino = normalizar(busqueda.value.trim());
  return props.registros.filter(
    r =>
      (!estado.value || r.activo === ESTADOS[estado.value]) &&
      (normalizar(r.nombre).includes(termino) ||
        normalizar(r.codigo).includes(termino))
  );
});

const claveTipo = computed(() => props.tipo.toUpperCase());
const campos = computed(() => CAMPOS[props.tipo].filter(c => !c.soloModal));
const tituloColumna = key => t(`TICKETS.ADMIN.COLUMNS.${key.toUpperCase()}`);
const tituloNombre = computed(() =>
  t(`TICKETS.ADMIN.RECORD.${claveTipo.value}.NAME`)
);
const encabezados = computed(() => [
  tituloNombre.value,
  tituloColumna('codigo'),
  ...campos.value.map(c => tituloColumna(c.key)),
  tituloColumna('estado'),
  ...(props.editable ? [tituloColumna('acciones')] : []),
]);

const nombreEn = (lista, clave, valor) =>
  lista.find(item => item[clave] === valor)?.nombre;

const textoDe = (campo, registro) => {
  const valor = registro[campo.key];
  if (campo.tipo === 'bool') {
    return t(`TICKETS.ADMIN.TABLE.${valor ? 'YES' : 'NO'}`);
  }
  if (valor === null || valor === undefined || valor === '') return VACIO;
  if (campo.key === 'plazo_dias_habiles') {
    return t('TICKETS.ADMIN.TABLE.DAYS', { n: valor }, valor);
  }
  if (campo.tipo === 'enum') {
    return t(`TICKETS.ADMIN.ENUM.${valor.toUpperCase()}`);
  }
  if (campo.tipo === 'categoria') {
    return nombreEn(props.categorias, 'id', valor) || VACIO;
  }
  // un codigo que ya no esta en el catalogo se muestra tal cual, para corregirlo
  if (campo.tipo === 'proceso') {
    return nombreEn(props.procesos, 'codigo', valor) || valor;
  }
  if (campo.key === 'regla') return valor.replaceAll('_', ' ');
  return valor;
};

const etiquetaEstado = registro => {
  const clave = registro.activo ? 'ACTIVE' : 'INACTIVE';
  return t(`TICKETS.ADMIN.${clave}${esFemenino(props.tipo) ? '' : '_M'}`);
};

const acciones = registro => [
  {
    alClic: () => emit('editar', registro),
    icono: 'i-lucide-pencil',
    label: t('TICKETS.ADMIN.EDIT'),
    color:
      'hover:bg-n-blue-3 hover:text-n-blue-11 focus-visible:bg-n-blue-3 focus-visible:text-n-blue-11',
  },
  {
    alClic: () => emit('alternarActivo', registro),
    icono: 'i-lucide-power',
    label: t(`TICKETS.ADMIN.${registro.activo ? 'DEACTIVATE' : 'ACTIVATE'}`),
    color: registro.activo
      ? 'hover:bg-n-ruby-3 hover:text-n-ruby-11 focus-visible:bg-n-ruby-3 focus-visible:text-n-ruby-11'
      : 'hover:bg-n-teal-3 hover:text-n-teal-11 focus-visible:bg-n-teal-3 focus-visible:text-n-teal-11',
  },
  {
    alClic: () => emit('borrar', registro),
    icono: 'i-lucide-trash-2',
    label: t('TICKETS.ADMIN.DELETE_CONFIRM'),
    color:
      'hover:bg-n-ruby-3 hover:text-n-ruby-11 focus-visible:bg-n-ruby-3 focus-visible:text-n-ruby-11',
  },
];
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex flex-wrap items-center gap-2">
      <label
        class="flex items-center flex-1 gap-2 px-3 border rounded-lg min-w-40 border-n-weak bg-n-surface-1 focus-within:border-n-blue-9"
      >
        <span class="i-lucide-search size-4 shrink-0 text-n-slate-10" />
        <input
          v-model="busqueda"
          type="search"
          class="w-full h-9 !p-0 !m-0 text-sm !bg-transparent !outline-none reset-base text-n-slate-12 placeholder:text-n-slate-10"
          :placeholder="t('TICKETS.ADMIN.TABLE.SEARCH')"
          :aria-label="t('TICKETS.ADMIN.TABLE.SEARCH')"
        />
      </label>
      <Select
        v-model="estado"
        :options="opcionesEstado"
        :aria-label="tituloColumna('estado')"
      />
      <Button
        v-if="editable"
        data-testid="btn-crear"
        icon="i-lucide-plus"
        :label="t(`TICKETS.ADMIN.RECORD.${claveTipo}.NEW`)"
        @click="emit('crear')"
      />
    </div>

    <div
      class="overflow-hidden border rounded-lg border-n-weak bg-n-solid-1 text-n-slate-12"
    >
      <div class="overflow-x-auto">
        <table class="block w-full text-sm md:table">
          <thead class="hidden md:table-header-group">
            <tr>
              <th
                v-for="titulo in encabezados"
                :key="titulo"
                scope="col"
                class="px-3 xl:px-4 py-3.5 font-semibold text-start text-n-slate-11"
                :class="titulo === tituloColumna('acciones') ? FIJA : ''"
              >
                {{ titulo }}
              </th>
            </tr>
          </thead>
          <tbody class="block md:table-row-group">
            <tr
              v-for="registro in visibles"
              :key="registro.id"
              class="block p-2 border-t border-n-weak first:border-t-0 md:first:border-t md:table-row hover:bg-n-alpha-1"
            >
              <td :class="CELDA">
                <span :class="ROTULO">{{ tituloNombre }}</span>
                <span class="font-semibold">{{ registro.nombre }}</span>
              </td>
              <td :class="CELDA">
                <span :class="ROTULO">{{ tituloColumna('codigo') }}</span>
                <code
                  class="px-2 py-1 font-mono text-xs break-all rounded md:whitespace-nowrap bg-n-slate-3 text-n-slate-11"
                >
                  {{ registro.codigo }}
                </code>
              </td>
              <td v-for="campo in campos" :key="campo.key" :class="CELDA">
                <span :class="ROTULO">{{ tituloColumna(campo.key) }}</span>
                <!-- genera_radicado no es un booleano cualquiera: apagarlo saca la
                   categoria del conteo frente a la SIC (ADM-02) -->
                <span
                  v-if="campo.key === 'genera_radicado'"
                  class="flex items-center gap-3"
                >
                  <Interruptor
                    v-tooltip.top="t('TICKETS.ADMIN.GENERA_RADICADO_AVISO')"
                    :model-value="registro.genera_radicado"
                    :label="`${registro.nombre} · ${tituloColumna(campo.key)}`"
                    :disabled="!editable"
                    @update:model-value="emit('alternarSic', registro)"
                  />
                  <span
                    :class="
                      registro.genera_radicado
                        ? 'text-n-slate-11'
                        : 'text-n-amber-11'
                    "
                  >
                    {{
                      registro.genera_radicado
                        ? t('TICKETS.ADMIN.TABLE.WITH_FILING')
                        : t('TICKETS.ADMIN.TABLE.WITHOUT_FILING')
                    }}
                  </span>
                </span>
                <span
                  v-else
                  :class="
                    campo.tipo === 'bool' && registro[campo.key]
                      ? 'text-n-teal-11 font-medium'
                      : ''
                  "
                >
                  {{ textoDe(campo, registro) }}
                </span>
              </td>
              <td :class="CELDA">
                <span :class="ROTULO">{{ tituloColumna('estado') }}</span>
                <span
                  class="px-2.5 py-1 text-xs font-medium rounded-full"
                  :class="
                    registro.activo
                      ? 'bg-n-teal-3 text-n-teal-11'
                      : 'bg-n-gray-3 text-n-gray-11'
                  "
                >
                  {{ etiquetaEstado(registro) }}
                </span>
              </td>
              <td v-if="editable" :class="[CELDA, FIJA]">
                <span :class="ROTULO">{{ tituloColumna('acciones') }}</span>
                <span class="flex gap-1">
                  <button
                    v-for="accion in acciones(registro)"
                    :key="accion.icono"
                    v-tooltip.top="accion.label"
                    type="button"
                    class="grid p-2 transition-colors rounded-lg place-content-center text-n-slate-11"
                    :class="accion.color"
                    :aria-label="accion.label"
                    @click="accion.alClic"
                  >
                    <span :class="accion.icono" class="size-4" />
                  </button>
                </span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p
        v-if="!visibles.length"
        class="p-8 mb-0 text-sm text-center border-t border-n-weak text-n-slate-11"
      >
        {{
          registros.length
            ? t('TICKETS.ADMIN.TABLE.NO_RESULTS')
            : t('TICKETS.ADMIN.TABLE.NO_RECORDS')
        }}
      </p>
      <p
        class="px-4 py-3 mb-0 text-xs border-t border-n-weak text-n-slate-11"
        aria-live="polite"
      >
        {{
          t('TICKETS.ADMIN.TABLE.COUNT', {
            visibles: visibles.length,
            total: registros.length,
          })
        }}
      </p>
    </div>
  </div>
</template>
