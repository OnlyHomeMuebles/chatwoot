<script setup>
import { computed, ref, useTemplateRef } from 'vue';
import { useI18n } from 'vue-i18n';
import { useElementSize } from '@vueuse/core';
import ChartTooltip from './ChartTooltip.vue';
import {
  formatearEje,
  formatearValor,
  topeDeEje,
} from 'dashboard/helper/helic3/numero';

// IND-21: barras horizontales del Dash CX ("Ratio por tienda", "Detalle
// tipificado", "Peticiones por motivo"), en SVG propio como las demás
// gráficas de helic3 (sin librerías nuevas). Ordenadas de mayor a menor, alto
// = max(280, filas × 30) px como en el Dash CX, tooltip con el formato de la
// métrica y clic que emite la clave de la fila.
//
// A diferencia de las verticales, esta no escala con viewBox: con 30 px por
// fila el alto es fijo, así que el viewBox toma el ancho medido del contenedor
// para que el texto no se deforme ni se encoja.
const props = defineProps({
  items: { type: Array, required: true }, // [{ clave?, etiqueta, valor }]
  format: { type: String, default: 'numero' },
  ariaLabel: { type: String, required: true },
  // nombre de la métrica en el tooltip ("Ratio", "Garantías")
  valueLabel: { type: String, required: true },
  selected: { type: [String, Number], default: null },
});

const emit = defineEmits(['select']);

const { t, locale } = useI18n();

const ALTO_MINIMO = 280;
const ALTO_FILA = 30;
const GROSOR_MAXIMO = 22;
const ANCHO_POR_DEFECTO = 600;
const ANCHO_CARACTER = 6.2;
const PAD_TOP = 4;
const PAD_BOTTOM = 22;
const PAD_RIGHT = 56;
const GRID_STEPS = 4;

const contenedor = useTemplateRef('contenedor');
const { width: anchoMedido } = useElementSize(contenedor);
const ancho = computed(() => anchoMedido.value || ANCHO_POR_DEFECTO);

const claveDe = item => item.clave ?? item.etiqueta;

const ordenados = computed(() =>
  [...props.items].sort((a, b) => (b.valor || 0) - (a.valor || 0))
);

const alto = computed(() =>
  Math.max(ALTO_MINIMO, ordenados.value.length * ALTO_FILA)
);
const anchoEtiquetas = computed(() => Math.min(200, ancho.value * 0.38));
const inicioBarras = computed(() => anchoEtiquetas.value + 8);
const anchoBarras = computed(() =>
  Math.max(1, ancho.value - inicioBarras.value - PAD_RIGHT)
);
const altoFila = computed(
  () => (alto.value - PAD_TOP - PAD_BOTTOM) / (ordenados.value.length || 1)
);
const grosor = computed(() => Math.min(GROSOR_MAXIMO, altoFila.value * 0.7));
const maximo = computed(() =>
  topeDeEje(
    Math.max(...ordenados.value.map(item => item.valor || 0), 0),
    GRID_STEPS,
    {
      entero: props.format !== 'porcentaje',
    }
  )
);

const formato = valor => formatearValor(valor, props.format, locale.value);

const recortar = texto => {
  const maxCaracteres = Math.floor(anchoEtiquetas.value / ANCHO_CARACTER);
  return texto.length > maxCaracteres
    ? `${texto.slice(0, maxCaracteres - 1)}…`
    : texto;
};

const filas = computed(() =>
  ordenados.value.map((item, indice) => {
    const centro = PAD_TOP + (indice + 0.5) * altoFila.value;
    return {
      clave: claveDe(item),
      etiqueta: item.etiqueta,
      etiquetaCorta: recortar(String(item.etiqueta)),
      valor: item.valor || 0,
      yFila: PAD_TOP + indice * altoFila.value,
      yBarra: centro - grosor.value / 2,
      yTexto: centro + 3,
      largo: ((item.valor || 0) / maximo.value) * anchoBarras.value,
    };
  })
);

const lineasGuia = computed(() =>
  Array.from({ length: GRID_STEPS + 1 }, (_, indice) => {
    const fraccion = indice / GRID_STEPS;
    return {
      x: inicioBarras.value + fraccion * anchoBarras.value,
      valor: formatearEje(fraccion * maximo.value, props.format, locale.value),
    };
  })
);

const atenuada = fila =>
  props.selected !== null && props.selected !== fila.clave;

const activa = ref(null);
const tooltip = computed(() => {
  const fila = activa.value;
  if (!fila) return null;
  return {
    x: ((inicioBarras.value + fila.largo / 2) / ancho.value) * 100,
    y: (fila.yBarra / alto.value) * 100,
    titulo: fila.etiqueta,
    lineas: [{ etiqueta: props.valueLabel, valor: formato(fila.valor) }],
  };
});
</script>

<template>
  <div ref="contenedor" class="relative w-full">
    <p v-if="!items.length" class="py-8 text-sm text-center text-n-slate-11">
      {{ t('HELIC3_INDICADORES.EMPTY') }}
    </p>
    <template v-else>
      <svg
        :height="alto"
        :viewBox="`0 0 ${ancho} ${alto}`"
        role="img"
        :aria-label="ariaLabel"
        class="block w-full"
      >
        <g v-for="(linea, indice) in lineasGuia" :key="indice">
          <line
            :x1="linea.x"
            :x2="linea.x"
            :y1="PAD_TOP"
            :y2="alto - PAD_BOTTOM"
            class="stroke-n-weak"
          />
          <text
            :x="linea.x"
            :y="alto - 6"
            text-anchor="middle"
            class="fill-n-slate-10 text-[10px]"
          >
            {{ linea.valor }}
          </text>
        </g>
        <g
          v-for="fila in filas"
          :key="fila.clave"
          class="cursor-pointer"
          role="button"
          tabindex="0"
          :aria-label="fila.etiqueta"
          data-testid="barra-horizontal"
          @click="emit('select', fila.clave)"
          @keydown.enter="emit('select', fila.clave)"
          @mouseenter="activa = fila"
          @mouseleave="activa = null"
          @focus="activa = fila"
          @blur="activa = null"
        >
          <rect
            x="0"
            :y="fila.yFila"
            :width="ancho"
            :height="altoFila"
            :class="activa === fila ? 'fill-n-slate-4/40' : 'fill-transparent'"
          />
          <text
            :x="anchoEtiquetas"
            :y="fila.yTexto"
            text-anchor="end"
            class="text-[11px]"
            :class="
              selected === fila.clave
                ? 'fill-n-blue-11 font-medium'
                : 'fill-n-slate-11'
            "
          >
            {{ fila.etiquetaCorta }}
          </text>
          <rect
            :x="inicioBarras"
            :y="fila.yBarra"
            :width="Math.max(fila.largo, 1)"
            :height="grosor"
            rx="3"
            class="fill-n-blue-9"
            :class="{ 'opacity-40': atenuada(fila) }"
          />
          <text
            :x="inicioBarras + fila.largo + 6"
            :y="fila.yTexto"
            class="fill-n-slate-12 text-[10px] tabular-nums"
          >
            {{ formato(fila.valor) }}
          </text>
        </g>
      </svg>
      <ChartTooltip v-if="tooltip" v-bind="tooltip" />
    </template>
  </div>
</template>
