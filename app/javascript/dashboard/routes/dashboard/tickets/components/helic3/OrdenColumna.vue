<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

// BAN-03: encabezado de columna ordenable de la bandeja. Clic en el nombre abre
// tres opciones (de menor a mayor, de mayor a menor, por defecto). El orden lo
// resuelve el servidor (la bandeja pagina en el backend); este componente solo
// emite la eleccion: 'asc', 'desc' o '' (volver al orden por defecto).
const props = defineProps({
  label: { type: String, required: true },
  columna: { type: String, required: true },
  // orden vigente de la bandeja: { sort, direction }
  orden: { type: Object, default: () => ({ sort: '', direction: '' }) },
  // la ultima columna abre el menu hacia la izquierda para no salirse
  alinearFinal: { type: Boolean, default: false },
});

const emit = defineEmits(['ordenar']);
const { t } = useI18n();
const abierto = ref(false);

const direccionActiva = computed(() =>
  props.orden.sort === props.columna ? props.orden.direction : ''
);

const icono = computed(
  () =>
    ({ asc: 'i-lucide-arrow-up', desc: 'i-lucide-arrow-down' })[
      direccionActiva.value
    ] || 'i-lucide-chevrons-up-down'
);

const opciones = computed(() => [
  {
    label: t('TICKETS.INBOX.SORT.ASC'),
    action: 'ordenar',
    value: 'asc',
    icon: 'i-lucide-arrow-up',
    isSelected: direccionActiva.value === 'asc',
  },
  {
    label: t('TICKETS.INBOX.SORT.DESC'),
    action: 'ordenar',
    value: 'desc',
    icon: 'i-lucide-arrow-down',
    isSelected: direccionActiva.value === 'desc',
  },
  {
    label: t('TICKETS.INBOX.SORT.DEFAULT'),
    action: 'ordenar',
    value: '',
    icon: 'i-lucide-rotate-ccw',
    isSelected: !direccionActiva.value,
  },
]);

const elegir = ({ value }) => {
  abierto.value = false;
  emit('ordenar', value);
};
</script>

<template>
  <div v-on-clickaway="() => (abierto = false)" class="relative inline-flex">
    <button
      type="button"
      class="inline-flex items-center gap-1 -mx-1 px-1 py-0.5 font-medium rounded-md hover:bg-n-alpha-2 hover:text-n-slate-12"
      :class="direccionActiva ? 'text-n-slate-12' : ''"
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
    </button>
    <DropdownMenu
      v-if="abierto"
      :menu-items="opciones"
      class="mt-1 w-48 top-full font-normal"
      :class="
        alinearFinal ? 'ltr:right-0 rtl:left-0' : 'ltr:left-0 rtl:right-0'
      "
      @action="elegir"
    />
  </div>
</template>
