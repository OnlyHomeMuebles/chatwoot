<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import ChartTooltip from './ChartTooltip.vue';
import {
  formatearEje,
  formatearValor,
  topeDeEje,
} from 'dashboard/helper/helic3/numero';

// Paridad con el Dash CX ("Garantias/Devoluciones por motivo", "Detalle
// tipificado"): grafico de barras agrupadas, una serie coloreada por motivo/
// detalle, agrupadas por trimestre. @chatwoot/viz no trae este tipo (solo
// Bar/Donut/Heatmap/Line/Percentage/Sankey de una sola serie), asi que se
// arma a mano con SVG, mismo criterio que ComboBarLineChart.vue.
//
// IND-21: el clic emite la categoria Y la serie de la barra tocada (null si
// fue en el espacio libre de la categoria), para que el padre decida: abrir
// el trimestre o filtrar el motivo. Tooltip propio por barra y leyenda
// arriba. `categories` son claves ('T1'); lo que se ve sale de
// `categoryLabels` ("T1 (Ene–Mar)").
const props = defineProps({
  categories: { type: Array, required: true },
  categoryLabels: { type: Array, default: null },
  series: { type: Array, required: true }, // [{ nombre, valores: number[] }]
  ariaLabel: { type: String, required: true },
  height: { type: Number, default: 240 },
  selectedCategory: { type: String, default: null },
  format: { type: String, default: 'numero' },
});

const emit = defineEmits(['selectCategory']);

const { locale } = useI18n();

// Series en el orden del tema Nogal (docs/helic3/tema-nogal.md): teal Only Home,
// verde, nogal, ocre, ladrillo y gris cálido. Sin violet: en Nogal es el mismo
// marrón que iris y dos series saldrían iguales.
const PALETA = [
  'fill-n-blue-9',
  'fill-n-teal-9',
  'fill-n-iris-9',
  'fill-n-amber-9',
  'fill-n-ruby-9',
  'fill-n-slate-10',
];
const PALETA_LEYENDA = [
  'bg-n-blue-9',
  'bg-n-teal-9',
  'bg-n-iris-9',
  'bg-n-amber-9',
  'bg-n-ruby-9',
  'bg-n-slate-10',
];

const WIDTH = 600;
const PAD_RIGHT = 12;
const PAD_TOP = 16;
const PAD_BOTTOM = 28;
const GRID_STEPS = 4;

// IND-28: en pesos el eje necesita más espacio que en conteos.
const PAD_LEFT = computed(() => (props.format === 'moneda' ? 56 : 34));
const plotWidth = computed(() => WIDTH - PAD_LEFT.value - PAD_RIGHT);
const plotHeight = computed(() => props.height - PAD_TOP - PAD_BOTTOM);
const cantidadCategorias = computed(() => props.categories.length || 1);

const maxValor = computed(() =>
  topeDeEje(
    Math.max(
      ...props.series.flatMap(serie => serie.valores.map(v => v || 0)),
      0
    ),
    GRID_STEPS,
    { entero: props.format === 'numero' }
  )
);

const anchoGrupo = computed(() => plotWidth.value / cantidadCategorias.value);
const anchoBarra = computed(() =>
  Math.min(16, (anchoGrupo.value * 0.7) / (props.series.length || 1))
);

const coordenadaY = valor =>
  PAD_TOP + plotHeight.value - (valor / maxValor.value) * plotHeight.value;

const gruposDeBarras = computed(() =>
  props.categories.map((categoria, indiceCategoria) => {
    const inicioGrupo =
      PAD_LEFT.value +
      indiceCategoria * anchoGrupo.value +
      (anchoGrupo.value - anchoBarra.value * props.series.length) / 2;
    const barras = props.series.map((serie, indiceSerie) => {
      const valor = serie.valores[indiceCategoria] || 0;
      const y = coordenadaY(valor);
      return {
        x: inicioGrupo + indiceSerie * anchoBarra.value,
        y,
        alto: PAD_TOP + plotHeight.value - y,
        valor,
        color: PALETA[indiceSerie % PALETA.length],
        leyenda: PALETA_LEYENDA[indiceSerie % PALETA_LEYENDA.length],
        nombre: serie.nombre,
      };
    });
    return {
      categoria,
      etiqueta: props.categoryLabels?.[indiceCategoria] ?? categoria,
      barras,
      xCentro: PAD_LEFT.value + (indiceCategoria + 0.5) * anchoGrupo.value,
      xInicio: PAD_LEFT.value + indiceCategoria * anchoGrupo.value,
    };
  })
);

const lineasGuia = computed(() =>
  Array.from({ length: GRID_STEPS + 1 }, (_, indice) => {
    const fraccion = indice / GRID_STEPS;
    return {
      y: PAD_TOP + plotHeight.value - fraccion * plotHeight.value,
      valor: formatearEje(
        fraccion * maxValor.value,
        props.format,
        locale.value
      ),
    };
  })
);

// La serie sale del data-serie de la barra tocada; un clic en el fondo del
// grupo (o Enter) solo trae la categoria.
const seleccionar = (categoria, evento) => {
  emit('selectCategory', categoria, evento?.target?.dataset?.serie ?? null);
};

const activa = ref(null);
const tooltip = computed(() => {
  if (!activa.value) return null;
  const { grupo, barra } = activa.value;
  return {
    x: ((barra.x + anchoBarra.value / 2) / WIDTH) * 100,
    y: (barra.y / props.height) * 100,
    titulo: grupo.etiqueta,
    lineas: [
      {
        etiqueta: barra.nombre,
        valor: formatearValor(barra.valor, props.format, locale.value),
        color: barra.leyenda,
      },
    ],
  };
});
</script>

<template>
  <div>
    <div
      class="flex flex-wrap justify-center gap-x-4 gap-y-1 mb-2 text-xs text-n-slate-11"
    >
      <span
        v-for="(serie, indice) in series"
        :key="serie.nombre"
        class="inline-flex items-center gap-1.5"
      >
        <span
          class="w-2 h-2 rounded-sm"
          :class="PALETA_LEYENDA[indice % PALETA_LEYENDA.length]"
        />
        {{ serie.nombre }}
      </span>
    </div>
    <div class="relative">
      <svg
        :viewBox="`0 0 ${WIDTH} ${height}`"
        role="img"
        :aria-label="ariaLabel"
        class="w-full h-auto"
      >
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
            {{ linea.valor }}
          </text>
        </g>
        <g
          v-for="grupo in gruposDeBarras"
          :key="grupo.categoria"
          class="cursor-pointer"
          role="button"
          tabindex="0"
          :aria-label="grupo.etiqueta"
          data-testid="grupo-categoria"
          @click="seleccionar(grupo.categoria, $event)"
          @keydown.enter="seleccionar(grupo.categoria)"
        >
          <rect
            :x="grupo.xInicio"
            :y="PAD_TOP"
            :width="anchoGrupo"
            :height="plotHeight"
            :class="
              selectedCategory === grupo.categoria
                ? 'fill-n-blue-3/40'
                : 'fill-transparent'
            "
          />
          <rect
            v-for="barra in grupo.barras"
            :key="`${grupo.categoria}-${barra.nombre}`"
            :x="barra.x"
            :y="barra.y"
            :width="anchoBarra"
            :height="barra.alto"
            :data-serie="barra.nombre"
            rx="1.5"
            :class="[
              barra.color,
              { 'opacity-60': activa && activa.barra !== barra },
            ]"
            @mouseenter="activa = { grupo, barra }"
            @mouseleave="activa = null"
          />
          <text
            :x="grupo.xCentro"
            :y="height - 10"
            text-anchor="middle"
            class="fill-n-slate-10 text-[9px]"
            :class="{
              'font-medium fill-n-blue-11':
                selectedCategory === grupo.categoria,
            }"
          >
            {{ grupo.etiqueta }}
          </text>
        </g>
      </svg>
      <ChartTooltip v-if="tooltip" v-bind="tooltip" />
    </div>
  </div>
</template>
