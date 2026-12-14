<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import ChartTooltip from './ChartTooltip.vue';
import { formatearValor, topeDeEje } from 'dashboard/helper/helic3/numero';

// Combo de barras + linea (mockup v12, "Recuento vs. ratio"): @chatwoot/viz
// no trae un tipo de grafica combinada (solo Bar/Donut/Heatmap/Line/
// Percentage/Sankey), asi que se arma a mano con SVG, igual que el propio
// mockup (su funcion comboChart tambien es SVG plano, sin libreria).
//
// IND-21: como el Dash CX -- titulo en cada eje, tooltip propio al pasar por
// una categoria (barra y punto a la vez), clic en la categoria emite su clave
// y leyenda abajo. `categories` son claves (p. ej. '2026-01'); lo que se ve
// sale de `categoryLabels` ("Enero").
const props = defineProps({
  categories: { type: Array, required: true },
  categoryLabels: { type: Array, default: null },
  barData: { type: Array, required: true },
  barLabel: { type: String, required: true },
  barAxisTitle: { type: String, default: '' },
  barFormat: { type: String, default: 'numero' },
  lineData: { type: Array, required: true },
  lineLabel: { type: String, required: true },
  lineAxisTitle: { type: String, default: '' },
  lineFormat: { type: String, default: 'porcentaje' },
  // tope fijo del eje derecho (100 para un % que no puede pasar de 100)
  lineMax: { type: Number, default: null },
  selectedCategory: { type: String, default: null },
  ariaLabel: { type: String, required: true },
  height: { type: Number, default: 260 },
});

const emit = defineEmits(['selectCategory']);

const { locale } = useI18n();

const WIDTH = 600;
const PAD_LEFT = 46;
const PAD_RIGHT = 50;
const PAD_TOP = 16;
const PAD_BOTTOM = 28;
const GRID_STEPS = 4;

const plotWidth = WIDTH - PAD_LEFT - PAD_RIGHT;
const plotHeight = computed(() => props.height - PAD_TOP - PAD_BOTTOM);
const baseY = computed(() => PAD_TOP + plotHeight.value);

const cantidadCategorias = computed(() => props.categories.length || 1);
const anchoCategoria = computed(() => plotWidth / cantidadCategorias.value);
const maxBarra = computed(() =>
  topeDeEje(Math.max(...props.barData.map(valor => valor || 0), 0), GRID_STEPS)
);
const maxLinea = computed(
  () =>
    props.lineMax ??
    topeDeEje(Math.max(...props.lineData.map(v => v || 0), 0), GRID_STEPS, {
      entero: false,
    })
);

const etiquetaDe = indice =>
  props.categoryLabels?.[indice] ?? props.categories[indice];
const coordenadaX = indice => PAD_LEFT + (indice + 0.5) * anchoCategoria.value;
const coordenadaY = (valor, maximo) =>
  baseY.value - (Math.min(valor || 0, maximo) / maximo) * plotHeight.value;

const anchoBarra = computed(() => Math.min(22, anchoCategoria.value * 0.6));

const columnas = computed(() =>
  props.categories.map((clave, indice) => {
    const yBarra = coordenadaY(props.barData[indice], maxBarra.value);
    return {
      clave,
      etiqueta: etiquetaDe(indice),
      x: coordenadaX(indice),
      xInicio: PAD_LEFT + indice * anchoCategoria.value,
      yBarra,
      altoBarra: baseY.value - yBarra,
      yPunto: coordenadaY(props.lineData[indice], maxLinea.value),
      valorBarra: props.barData[indice] || 0,
      valorLinea: props.lineData[indice] || 0,
    };
  })
);

const trazoLinea = computed(() =>
  columnas.value
    .map(
      (columna, indice) => `${indice ? 'L' : 'M'}${columna.x} ${columna.yPunto}`
    )
    .join(' ')
);

const formato = (valor, tipo) => formatearValor(valor, tipo, locale.value);

const lineasGuia = computed(() =>
  Array.from({ length: GRID_STEPS + 1 }, (_, indice) => {
    const fraccion = indice / GRID_STEPS;
    return {
      y: baseY.value - fraccion * plotHeight.value,
      izquierda: formato(fraccion * maxBarra.value, props.barFormat),
      derecha: formato(fraccion * maxLinea.value, props.lineFormat),
    };
  })
);

const mostrarEtiquetaX = indice =>
  cantidadCategorias.value <= 8 || indice % 2 === 0;

const atenuada = columna =>
  props.selectedCategory !== null && props.selectedCategory !== columna.clave;

const activa = ref(null);
const tooltip = computed(() => {
  const columna = activa.value;
  if (!columna) return null;
  return {
    x: (columna.x / WIDTH) * 100,
    y: (Math.min(columna.yBarra, columna.yPunto) / props.height) * 100,
    titulo: columna.etiqueta,
    lineas: [
      {
        etiqueta: props.barLabel,
        valor: formato(columna.valorBarra, props.barFormat),
        color: 'bg-n-blue-9',
      },
      {
        etiqueta: props.lineLabel,
        valor: formato(columna.valorLinea, props.lineFormat),
        color: 'bg-n-teal-9',
      },
    ],
  };
});
</script>

<template>
  <div>
    <div class="relative">
      <svg
        :viewBox="`0 0 ${WIDTH} ${height}`"
        role="img"
        :aria-label="ariaLabel"
        class="w-full h-auto"
      >
        <text
          v-if="barAxisTitle"
          :transform="`translate(10 ${PAD_TOP + plotHeight / 2}) rotate(-90)`"
          text-anchor="middle"
          class="fill-n-slate-11 text-[10px]"
        >
          {{ barAxisTitle }}
        </text>
        <text
          v-if="lineAxisTitle"
          :transform="`translate(${WIDTH - 8} ${PAD_TOP + plotHeight / 2}) rotate(90)`"
          text-anchor="middle"
          class="fill-n-slate-11 text-[10px]"
        >
          {{ lineAxisTitle }}
        </text>
        <g v-for="(linea, indice) in lineasGuia" :key="indice">
          <line
            :x1="PAD_LEFT"
            :x2="WIDTH - PAD_RIGHT"
            :y1="linea.y"
            :y2="linea.y"
            class="stroke-n-weak"
          />
          <text
            :x="PAD_LEFT - 6"
            :y="linea.y + 3"
            text-anchor="end"
            class="fill-n-slate-10 text-[9px]"
          >
            {{ linea.izquierda }}
          </text>
          <text
            :x="WIDTH - PAD_RIGHT + 6"
            :y="linea.y + 3"
            class="fill-n-slate-10 text-[9px]"
          >
            {{ linea.derecha }}
          </text>
        </g>
        <g
          v-for="(columna, indice) in columnas"
          :key="columna.clave"
          class="cursor-pointer"
          role="button"
          tabindex="0"
          :aria-label="columna.etiqueta"
          data-testid="combo-categoria"
          @click="emit('selectCategory', columna.clave)"
          @keydown.enter="emit('selectCategory', columna.clave)"
          @mouseenter="activa = columna"
          @mouseleave="activa = null"
          @focus="activa = columna"
          @blur="activa = null"
        >
          <rect
            :x="columna.xInicio"
            :y="PAD_TOP"
            :width="anchoCategoria"
            :height="plotHeight"
            :class="
              activa === columna ? 'fill-n-slate-4/40' : 'fill-transparent'
            "
          />
          <rect
            :x="columna.x - anchoBarra / 2"
            :y="columna.yBarra"
            :width="anchoBarra"
            :height="columna.altoBarra"
            rx="2"
            class="fill-n-blue-9"
            :class="{ 'opacity-40': atenuada(columna) }"
          />
          <text
            v-if="mostrarEtiquetaX(indice)"
            :x="columna.x"
            :y="height - 10"
            text-anchor="middle"
            class="text-[9px]"
            :class="
              selectedCategory === columna.clave
                ? 'fill-n-blue-11 font-medium'
                : 'fill-n-slate-10'
            "
          >
            {{ columna.etiqueta }}
          </text>
        </g>
        <path
          :d="trazoLinea"
          fill="none"
          class="stroke-n-teal-9 pointer-events-none"
          stroke-width="2"
        />
        <circle
          v-for="columna in columnas"
          :key="`punto-${columna.clave}`"
          :cx="columna.x"
          :cy="columna.yPunto"
          :r="activa === columna ? 4.5 : 3"
          class="fill-n-teal-9 pointer-events-none"
        />
      </svg>
      <ChartTooltip v-if="tooltip" v-bind="tooltip" />
    </div>
    <div
      class="flex flex-wrap justify-center gap-4 mt-2 text-xs text-n-slate-11"
    >
      <span class="inline-flex items-center gap-1.5">
        <span class="w-2 h-2 rounded-sm bg-n-blue-9" />
        {{ barLabel }}
      </span>
      <span class="inline-flex items-center gap-1.5">
        <span class="w-3 h-0.5 bg-n-teal-9" />
        {{ lineLabel }}
      </span>
    </div>
  </div>
</template>
