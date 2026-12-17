<script setup>
import { ref, computed, nextTick, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// FMT-08: lista de elementos de un set para un formato. Cada fila trae las mismas
// casillas que la plantilla pide (campos). Solo vale para el documento; el padre
// es dueño del arreglo (v-model) y lo resiembra al cambiar de ítem o formato.
const props = defineProps({
  modelValue: { type: Array, default: () => [] },
  campos: { type: Array, default: () => [] },
  nombreSet: { type: String, default: '' },
  maximo: { type: Number, default: 20 },
});
const emit = defineEmits(['update:modelValue']);
const { t } = useI18n();

const raiz = ref(null);
// casillas de las que el operador ya salió: solo esas se marcan en rojo si están
// vacías (no al abrir el modal). shortcut: se indexan por posición, así que quitar
// una fila puede correr una marca; es solo realce visual, no bloquea generar.
const tocados = ref(new Set());
const pendienteFoco = ref(false);

// 2 columnas si todas las casillas son de una línea; apiladas si hay un área
// (descripción), que necesita el ancho completo.
const enRejilla = computed(() =>
  props.campos.every(campo => campo.tipo !== 'area')
);

const esError = (indice, clave, valor) =>
  (valor || '').trim() === '' && tocados.value.has(`${indice}-${clave}`);

const marcarTocado = (indice, clave) => {
  tocados.value = new Set(tocados.value).add(`${indice}-${clave}`);
};

const actualizar = (indice, clave, valor) => {
  emit(
    'update:modelValue',
    props.modelValue.map((fila, i) =>
      i === indice ? { ...fila, [clave]: valor } : fila
    )
  );
};

const filaVacia = () =>
  props.campos.reduce((fila, { clave }) => ({ ...fila, [clave]: '' }), {});

const agregar = () => {
  if (props.modelValue.length >= props.maximo) return;
  pendienteFoco.value = true;
  emit('update:modelValue', [...props.modelValue, filaVacia()]);
};

const quitar = indice => {
  emit(
    'update:modelValue',
    props.modelValue.filter((_, i) => i !== indice)
  );
};

// el foco a la fila nueva va DESPUÉS de que el padre aplique el v-model: solo
// entonces la casilla existe en el DOM. La bandera evita enfocar al resembrar.
watch(
  () => props.modelValue.length,
  (ahora, antes) => {
    if (!pendienteFoco.value || ahora <= antes) return;
    pendienteFoco.value = false;
    nextTick(() => {
      raiz.value
        ?.querySelector(
          `[data-testid="campo-${ahora - 1}-${props.campos[0]?.clave}"]`
        )
        ?.focus();
    });
  }
);
</script>

<template>
  <div ref="raiz" class="flex flex-col gap-3">
    <!-- Cabecera del set: el nombre del ítem, de solo lectura -->
    <div
      data-testid="cabecera-set"
      class="flex flex-col gap-0.5 p-2 border rounded-lg border-n-weak bg-n-alpha-black1"
    >
      <span class="text-xs font-medium tracking-wide uppercase text-n-slate-11">
        {{ t('TICKETS.GENERAR_FORMATO.SET_LABEL') }}
      </span>
      <span class="text-sm font-medium text-n-slate-12">{{ nombreSet }}</span>
    </div>

    <div class="flex items-center justify-between">
      <span class="text-xs font-medium tracking-wide uppercase text-n-slate-11">
        {{ t('TICKETS.GENERAR_FORMATO.ELEMENTOS_SECCION') }}
      </span>
      <span data-testid="contador" class="text-xs text-n-slate-10">
        {{
          t('TICKETS.GENERAR_FORMATO.CONTADOR', {
            n: modelValue.length,
            max: maximo,
          })
        }}
      </span>
    </div>

    <div
      v-for="(fila, indice) in modelValue"
      :key="indice"
      :data-testid="`elemento-${indice}`"
      class="flex flex-col gap-2 p-3 border rounded-lg border-n-weak"
    >
      <div class="flex items-center justify-between">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('TICKETS.GENERAR_FORMATO.ELEMENTO_N', { n: indice + 1 }) }}
        </span>
        <Button
          v-if="modelValue.length > 1"
          sm
          ghost
          type="button"
          icon="i-lucide-trash-2"
          :data-testid="`quitar-${indice}`"
          :aria-label="
            t('TICKETS.GENERAR_FORMATO.QUITAR_ELEMENTO', { n: indice + 1 })
          "
          @click="quitar(indice)"
        />
      </div>

      <div
        :class="enRejilla ? 'grid grid-cols-2 gap-2' : 'flex flex-col gap-2'"
      >
        <label
          v-for="campo in campos"
          :key="campo.clave"
          class="flex flex-col gap-1 text-sm"
        >
          <span class="font-medium text-n-slate-12">{{ campo.etiqueta }}</span>
          <textarea
            v-if="campo.tipo === 'area'"
            :value="fila[campo.clave]"
            :data-testid="`campo-${indice}-${campo.clave}`"
            rows="2"
            class="p-2 text-sm border rounded border-n-weak bg-n-alpha-black1"
            :class="{
              'border-n-ruby-8': esError(
                indice,
                campo.clave,
                fila[campo.clave]
              ),
            }"
            @input="actualizar(indice, campo.clave, $event.target.value)"
            @blur="marcarTocado(indice, campo.clave)"
          />
          <input
            v-else
            :value="fila[campo.clave]"
            :data-testid="`campo-${indice}-${campo.clave}`"
            type="text"
            class="p-2 text-sm border rounded border-n-weak bg-n-alpha-black1"
            :class="{
              'border-n-ruby-8': esError(
                indice,
                campo.clave,
                fila[campo.clave]
              ),
            }"
            @input="actualizar(indice, campo.clave, $event.target.value)"
            @blur="marcarTocado(indice, campo.clave)"
          />
          <span
            v-if="esError(indice, campo.clave, fila[campo.clave])"
            class="text-xs text-n-ruby-11"
          >
            {{
              t('TICKETS.GENERAR_FORMATO.CASILLA_VACIA', {
                campo: campo.etiqueta,
              })
            }}
          </span>
        </label>
      </div>
    </div>

    <Button
      v-if="modelValue.length < maximo"
      sm
      faded
      type="button"
      icon="i-lucide-plus"
      data-testid="agregar"
      :label="t('TICKETS.GENERAR_FORMATO.AGREGAR_ELEMENTO')"
      @click="agregar"
    />

    <p class="text-xs text-n-slate-10">
      {{ t('TICKETS.GENERAR_FORMATO.SOLO_ESTE_DOC') }}
    </p>
  </div>
</template>
