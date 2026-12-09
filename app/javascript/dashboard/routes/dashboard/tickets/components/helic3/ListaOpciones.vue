<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// BAN-09: opciones de un filtro de la bandeja. Marca la elegida con ✓, muestra
// el conteo de BAN-07 cuando ya llego y, si se pide, un buscador que ignora
// tildes y mayusculas. La usan la barra, los menus de columna (BAN-10) y el
// panel «Más filtros» (BAN-11).
const props = defineProps({
  // [{ value, label, count, icono? }]; count null = sin conteo todavia
  opciones: { type: Array, required: true },
  // valor elegido; una lista si el filtro acepta varios
  seleccionado: { type: [String, Number, Array], default: '' },
  // rotulo de la opcion "todas" (valor vacio); sin el, no se muestra
  todos: { type: String, default: '' },
  titulo: { type: String, default: '' },
  buscador: { type: Boolean, default: false },
});

const emit = defineEmits(['elegir']);
const { t } = useI18n();
const busqueda = ref('');

const normalizar = texto =>
  String(texto)
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase();

const visibles = computed(() => {
  const lista = props.todos
    ? [{ value: '', label: props.todos, count: null }, ...props.opciones]
    : props.opciones;
  const termino = normalizar(busqueda.value.trim());
  if (!termino) return lista;
  return lista.filter(op => normalizar(op.label).includes(termino));
});

const elegida = valor => {
  if (Array.isArray(props.seleccionado)) {
    return valor === ''
      ? !props.seleccionado.length
      : props.seleccionado.includes(valor);
  }
  return String(props.seleccionado) === String(valor);
};
</script>

<template>
  <div class="flex flex-col gap-0.5">
    <p
      v-if="titulo"
      class="px-2 pt-1 pb-1 mb-0 text-xs font-medium tracking-wide uppercase text-n-slate-11"
    >
      {{ titulo }}
    </p>
    <div v-if="buscador" class="relative mb-1 shrink-0">
      <span
        class="absolute i-lucide-search size-3.5 top-2.5 start-3 text-n-slate-10"
      />
      <input
        v-model="busqueda"
        type="search"
        :placeholder="t('TICKETS.INBOX.FILTERS.SEARCH_OPTIONS')"
        class="w-full h-8 py-2 text-sm border-none rounded-lg reset-base focus:outline-none ps-9 pe-2 bg-n-alpha-black2 dark:bg-n-solid-1 text-n-slate-12"
      />
    </div>
    <button
      v-for="opcion in visibles"
      :key="String(opcion.value) || 'todas'"
      type="button"
      class="flex items-center w-full h-8 gap-2 px-2 text-sm rounded-lg shrink-0 hover:bg-n-alpha-1 text-start"
      :class="
        elegida(opcion.value)
          ? 'text-n-blue-11 bg-n-alpha-1 font-medium'
          : 'text-n-slate-12'
      "
      :aria-pressed="elegida(opcion.value)"
      @click="emit('elegir', opcion.value)"
    >
      <Icon
        v-if="opcion.icono"
        :icon="opcion.icono"
        class="size-3.5 shrink-0 text-n-slate-10"
      />
      <span class="flex-1 truncate">{{ opcion.label }}</span>
      <span
        v-if="opcion.count !== null && opcion.count !== undefined"
        class="text-xs tabular-nums text-n-slate-10"
      >
        {{ opcion.count }}
      </span>
      <Icon
        v-if="elegida(opcion.value)"
        icon="i-lucide-check"
        class="size-4 shrink-0"
      />
      <span v-else class="size-4 shrink-0" />
    </button>
    <p v-if="!visibles.length" class="px-2 py-1.5 mb-0 text-sm text-n-slate-11">
      {{ t('TICKETS.INBOX.FILTERS.NO_MATCHES') }}
    </p>
  </div>
</template>
