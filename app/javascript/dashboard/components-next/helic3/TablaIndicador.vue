<script setup>
import { useI18n } from 'vue-i18n';
import { formatearValor } from 'dashboard/helper/helic3/numero';

// IND-21: tabla de indicador del Dash CX -- columnas numéricas a la derecha,
// fila Total resaltada al final y "Sin datos" cuando el filtro no trae filas.
// Una celda se personaliza con el slot `celda-<clave>` (p. ej. el mes que se
// puede clickear para filtrar); la fila Total no usa slots. IND-22: una
// columna con `formato` ('numero' | 'porcentaje' | 'moneda') se pinta con ese
// formato, también en la fila Total. IND-25: un encabezado se personaliza con
// el slot `encabezado-<clave>` (el trimestre que se despliega) y una columna
// con `vacioSiCero` deja en blanco las celdas en 0, como las matrices del Dash CX.
const props = defineProps({
  // [{ clave, etiqueta, numerica?, formato?, clase?, vacioSiCero?, guionSiNulo? }]
  columnas: { type: Array, required: true },
  filas: { type: Array, required: true },
  total: { type: Object, default: null },
  claveFila: { type: [String, Function], required: true },
});

const { t, locale } = useI18n();

// IND-28: `guionSiNulo` pinta "—" cuando no hay valor (p. ej. % Dev./Fact.
// de una tienda sin facturas), en vez de un 0 que no es cierto.
const GUION = '—';
const mostrar = (columna, valor) => {
  if (columna.vacioSiCero && !valor) return '';
  if (columna.guionSiNulo && (valor === null || valor === undefined)) {
    return GUION;
  }
  return columna.formato
    ? formatearValor(valor, columna.formato, locale.value)
    : valor;
};

const claveDe = (fila, indice) =>
  typeof props.claveFila === 'function'
    ? props.claveFila(fila, indice)
    : (fila[props.claveFila] ?? `fila-${indice}`);

const claseCelda = columna => [
  'px-3 py-2',
  columna.numerica ? 'text-right tabular-nums' : 'text-left',
  columna.clase || 'text-n-slate-11',
];
</script>

<template>
  <div class="overflow-x-auto">
    <table class="w-full text-sm">
      <thead class="text-xs text-n-slate-11">
        <tr>
          <th
            v-for="columna in columnas"
            :key="columna.clave"
            class="px-3 py-2 font-medium whitespace-nowrap"
            :class="columna.numerica ? 'text-right' : 'text-left'"
          >
            <slot :name="`encabezado-${columna.clave}`" :columna="columna">
              {{ columna.etiqueta }}
            </slot>
          </th>
        </tr>
      </thead>
      <tbody>
        <tr
          v-for="(fila, indice) in filas"
          :key="claveDe(fila, indice)"
          class="border-t border-n-weak"
        >
          <td
            v-for="columna in columnas"
            :key="columna.clave"
            :class="claseCelda(columna)"
          >
            <slot
              :name="`celda-${columna.clave}`"
              :fila="fila"
              :valor="fila[columna.clave]"
            >
              {{ mostrar(columna, fila[columna.clave]) }}
            </slot>
          </td>
        </tr>
        <tr v-if="!filas.length">
          <td
            :colspan="columnas.length"
            class="px-3 py-6 text-center text-n-slate-11"
          >
            {{ t('HELIC3_INDICADORES.NO_DATA') }}
          </td>
        </tr>
        <tr
          v-else-if="total"
          class="font-semibold border-t-2 border-n-strong bg-n-alpha-1 text-n-slate-12"
        >
          <td
            v-for="columna in columnas"
            :key="columna.clave"
            class="px-3 py-2"
            :class="columna.numerica ? 'text-right tabular-nums' : 'text-left'"
          >
            {{ mostrar(columna, total[columna.clave]) }}
          </td>
        </tr>
      </tbody>
    </table>
  </div>
</template>
