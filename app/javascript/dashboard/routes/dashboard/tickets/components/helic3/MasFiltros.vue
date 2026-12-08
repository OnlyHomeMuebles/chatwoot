<script setup>
import { computed, onBeforeUnmount, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import {
  ESPERA_TEXTO_MS,
  estaActivo,
  vacioDe,
} from '../../composables/helic3/useFiltrosBandeja';
import { useOpcionesFiltros } from '../../composables/helic3/useOpcionesFiltros';

// BAN-11: panel «Más filtros», con los criterios que no estan en la barra. Se
// edita un borrador: nada se aplica hasta «Ver N casos», donde N es el total
// que devuelve GET helic3/pqr/filtros (BAN-07) con la vista y el borrador.
// Cerrar con ✕, Esc o clic afuera lo descarta; «Limpiar» vacia solo el panel.
const props = defineProps({
  filtros: { type: Object, required: true },
  // listas de useRotulosFiltros: { clave: [{ value, label, count }] }
  listas: { type: Object, required: true },
  // parametros() de useFiltrosBandeja: la vista actual
  parametros: { type: Function, required: true },
  // resumen(clave) de useRotulosFiltros
  resumen: { type: Function, required: true },
});

const emit = defineEmits(['aplicar']);
const { t } = useI18n();

// Filtros del panel (como los nombran las etiquetas) y sus parametros.
const FILTROS_PANEL = [
  'detalle_tipificado_id',
  'canal',
  'creado_por',
  'compra',
  'amparo',
  'centro_operacion',
  'factura',
  'producto',
];
const PARAMETROS = [
  'detalle_tipificado_id',
  'canal',
  'creado_por',
  'compra_desde',
  'compra_hasta',
  'amparo',
  'centro_operacion',
  'factura',
  'producto',
];
const DE_TEXTO = ['factura', 'producto'];

const vacio = () => Object.fromEntries(PARAMETROS.map(c => [c, vacioDe(c)]));
const borrador = reactive(vacio());

const activosAplicados = computed(
  () => FILTROS_PANEL.filter(clave => props.resumen(clave)).length
);
const activosBorrador = computed(() => {
  const { compra_desde: desde, compra_hasta: hasta, ...resto } = borrador;
  return (
    Object.values(resto).filter(estaActivo).length + (desde || hasta ? 1 : 0)
  );
});

// Total de casos con la vista y el borrador, sin tocar los conteos de la barra.
const { opciones, cargarOpciones } = useOpcionesFiltros();
const total = computed(() => opciones.value.total ?? null);
const contar = () => {
  const params = { ...props.parametros() };
  PARAMETROS.forEach(clave => {
    delete params[clave];
    if (estaActivo(borrador[clave])) params[clave] = borrador[clave];
  });
  cargarOpciones(params);
};

watch(
  () => PARAMETROS.filter(c => !DE_TEXTO.includes(c)).map(c => borrador[c]),
  contar,
  { deep: true }
);
let espera = null;
watch(
  () => DE_TEXTO.map(c => borrador[c]),
  () => {
    clearTimeout(espera);
    espera = setTimeout(contar, ESPERA_TEXTO_MS);
  }
);
onBeforeUnmount(() => clearTimeout(espera));

const panel = ref(null);
const abrir = () => {
  PARAMETROS.forEach(clave => {
    const valor = props.filtros[clave];
    borrador[clave] = Array.isArray(valor) ? [...valor] : valor;
  });
  contar();
  panel.value.open();
};

const limpiar = () => Object.assign(borrador, vacio());

const aplicar = () => {
  emit(
    'aplicar',
    Object.fromEntries(
      PARAMETROS.map(clave => {
        const valor = borrador[clave];
        return [clave, Array.isArray(valor) ? [...valor] : valor];
      })
    )
  );
  panel.value.close();
};

// Canal y Creado por aceptan varios; Amparo, uno (otro clic lo quita).
const alternar = (clave, valor) => {
  const actual = borrador[clave];
  if (Array.isArray(actual)) {
    borrador[clave] = actual.includes(valor)
      ? actual.filter(v => v !== valor)
      : [...actual, valor];
  } else {
    borrador[clave] = actual === valor ? '' : valor;
  }
};
const marcado = (clave, valor) =>
  Array.isArray(borrador[clave])
    ? borrador[clave].includes(valor)
    : borrador[clave] === valor;

const conTodos = (clave, todos) => [
  { value: '', label: t(`TICKETS.INBOX.FILTERS.${todos}`) },
  ...props.listas[clave].map(op => ({
    value: String(op.value),
    label: op.label,
  })),
];
const detalles = computed(() =>
  conTodos('detalle_tipificado_id', 'ALL_DETAILS')
);
const centros = computed(() => conTodos('centro_operacion', 'ALL_CENTERS'));

const SECCIONES_FICHAS = [
  { clave: 'canal', nombre: 'CHANNEL' },
  { clave: 'creado_por', nombre: 'CREATED_BY' },
];

const CLASE_TITULO =
  'mb-3 text-xs font-medium tracking-wide uppercase text-n-slate-11';
const CLASE_ROTULO = 'flex flex-col gap-1.5 text-sm text-n-slate-12';
const CLASE_CAMPO =
  'h-9 px-3 mb-0 text-sm rounded-lg reset-base outline outline-1 -outline-offset-1 outline-n-weak focus:outline-n-blue-9 bg-n-surface-1 text-n-slate-12';
const claseFicha = activa =>
  activa
    ? 'border-n-blue-9 bg-n-blue-3 text-n-blue-11 font-medium'
    : 'border-n-weak bg-n-solid-1 text-n-slate-12 hover:bg-n-alpha-1';
</script>

<template>
  <button
    type="button"
    class="flex items-center gap-1.5 px-3 text-xs font-medium border rounded-lg h-7 whitespace-nowrap"
    :class="
      activosAplicados
        ? 'bg-n-blue-3 border-n-blue-4 text-n-blue-11'
        : 'bg-n-solid-1 border-n-weak text-n-slate-12 hover:bg-n-alpha-1'
    "
    @click="abrir"
  >
    <Icon icon="i-lucide-list-filter" class="size-3.5 shrink-0" />
    {{
      activosAplicados
        ? t('TICKETS.INBOX.MORE_FILTERS.BUTTON_COUNT', { n: activosAplicados })
        : t('TICKETS.INBOX.MORE_FILTERS.BUTTON')
    }}
  </button>

  <SidePanel
    ref="panel"
    :title="t('TICKETS.INBOX.MORE_FILTERS.TITLE')"
    :description="
      t(
        'TICKETS.INBOX.MORE_FILTERS.ACTIVE',
        { n: activosBorrador },
        activosBorrador
      )
    "
    width="lg"
  >
    <div class="flex flex-col gap-6">
      <section>
        <h4 :class="CLASE_TITULO">{{ t('TICKETS.INBOX.GROUPS.CASE') }}</h4>
        <label :class="CLASE_ROTULO">
          {{ t('TICKETS.INBOX.FILTERS.DETAIL') }}
          <Select
            v-model="borrador.detalle_tipificado_id"
            :options="detalles"
            class="w-full [&>select]:w-full"
          />
        </label>
      </section>

      <section class="pt-6 border-t border-n-weak">
        <h4 :class="CLASE_TITULO">
          {{ t('TICKETS.INBOX.MORE_FILTERS.ORIGIN') }}
        </h4>
        <div class="flex flex-col gap-4">
          <div
            v-for="seccion in SECCIONES_FICHAS"
            :key="seccion.clave"
            class="flex flex-col gap-1.5"
          >
            <span class="text-sm text-n-slate-12">
              {{ t(`TICKETS.INBOX.FILTERS.${seccion.nombre}`) }}
            </span>
            <div class="flex flex-wrap gap-2">
              <button
                v-for="opcion in listas[seccion.clave]"
                :key="opcion.value"
                type="button"
                class="h-8 px-3 text-sm border rounded-full"
                :class="claseFicha(marcado(seccion.clave, opcion.value))"
                :aria-pressed="marcado(seccion.clave, opcion.value)"
                @click="alternar(seccion.clave, opcion.value)"
              >
                {{ opcion.label }}
              </button>
            </div>
          </div>
        </div>
      </section>

      <section class="pt-6 border-t border-n-weak">
        <h4 :class="CLASE_TITULO">
          {{ t('TICKETS.INBOX.MORE_FILTERS.DATES') }}
        </h4>
        <div class="flex flex-col gap-4">
          <div class="flex flex-col gap-1.5">
            <span class="text-sm text-n-slate-12">
              {{ t('TICKETS.INBOX.FILTERS.PURCHASE_DATE') }}
            </span>
            <div class="grid grid-cols-2 gap-3">
              <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                {{ t('TICKETS.INBOX.DATES.FROM') }}
                <input
                  v-model="borrador.compra_desde"
                  type="date"
                  :max="borrador.compra_hasta || undefined"
                  :class="CLASE_CAMPO"
                />
              </label>
              <label class="flex flex-col gap-1 text-xs text-n-slate-11">
                {{ t('TICKETS.INBOX.DATES.TO') }}
                <input
                  v-model="borrador.compra_hasta"
                  type="date"
                  :min="borrador.compra_desde || undefined"
                  :class="CLASE_CAMPO"
                />
              </label>
            </div>
          </div>
          <div class="flex flex-col gap-1.5">
            <span class="text-sm text-n-slate-12">
              {{ t('TICKETS.INBOX.FILTERS.COVERAGE') }}
            </span>
            <div class="flex flex-wrap gap-2">
              <button
                v-for="opcion in listas.amparo"
                :key="opcion.value"
                type="button"
                class="h-8 px-3 text-sm border rounded-full"
                :class="claseFicha(marcado('amparo', opcion.value))"
                :aria-pressed="marcado('amparo', opcion.value)"
                @click="alternar('amparo', opcion.value)"
              >
                {{ opcion.label }}
              </button>
            </div>
          </div>
        </div>
      </section>

      <section class="pt-6 border-t border-n-weak">
        <h4 :class="CLASE_TITULO">
          {{ t('TICKETS.INBOX.MORE_FILTERS.LOCATION') }}
        </h4>
        <div class="grid grid-cols-2 gap-4">
          <label :class="CLASE_ROTULO" class="col-span-2">
            {{ t('TICKETS.INBOX.FILTERS.OPERATION_CENTER') }}
            <Select
              v-model="borrador.centro_operacion"
              :options="centros"
              class="w-full [&>select]:w-full"
            />
          </label>
          <label :class="CLASE_ROTULO">
            {{ t('TICKETS.INBOX.FILTERS.INVOICE') }}
            <input
              v-model="borrador.factura"
              type="search"
              :placeholder="t('TICKETS.INBOX.MORE_FILTERS.INVOICE_PLACEHOLDER')"
              :class="CLASE_CAMPO"
            />
          </label>
          <label :class="CLASE_ROTULO">
            {{ t('TICKETS.INBOX.FILTERS.PRODUCT') }}
            <input
              v-model="borrador.producto"
              type="search"
              :placeholder="t('TICKETS.INBOX.MORE_FILTERS.PRODUCT_PLACEHOLDER')"
              :class="CLASE_CAMPO"
            />
          </label>
        </div>
      </section>
    </div>

    <template #footer>
      <div class="flex items-center justify-between gap-3">
        <button
          type="button"
          class="text-sm text-n-blue-11 hover:underline"
          @click="limpiar"
        >
          {{ t('TICKETS.INBOX.MORE_FILTERS.CLEAR') }}
        </button>
        <Button
          :label="
            total === null
              ? t('TICKETS.INBOX.MORE_FILTERS.APPLY')
              : t('TICKETS.INBOX.MORE_FILTERS.APPLY_COUNT', { n: total }, total)
          "
          color="blue"
          size="sm"
          @click="aplicar"
        />
      </div>
    </template>
  </SidePanel>
</template>
