<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import ConfirmButton from 'dashboard/components-next/button/ConfirmButton.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Editor from 'dashboard/components-next/Editor/Editor.vue';
import { valorDe, atributosDe, etiquetaDe, ayudaDe } from './disparadores';

// COR-04/07: tarjeta de una plantilla de correo. Es de PRESENTACION: no habla
// con el store, solo emite eventos al panel. Nace plegada: el encabezado dice a
// que evento responde (un proceso de garantia o el cierre del caso), el asunto
// y si esta activa; al abrirla se edita. gruposDisparador los arma el panel para el Select de Nogal. El
// cuerpo usa el editor de Chatwoot (Markdown); el servidor lo convierte a HTML.
const props = defineProps({
  plantilla: { type: Object, required: true },
  esAdmin: { type: Boolean, default: false },
  gruposDisparador: { type: Array, default: () => [] },
});
const emit = defineEmits([
  'guardar',
  'alternarActivo',
  'previsualizar',
  'prueba',
  'eliminar',
]);
const { t } = useI18n();

const abierta = ref(false);
const asunto = ref(props.plantilla.asunto);
const cuerpo = ref(props.plantilla.cuerpo);
const disparador = ref(valorDe(props.plantilla));

// si el panel recarga tras guardar, refleja el valor real del servidor.
watch(
  () => props.plantilla,
  nueva => {
    asunto.value = nueva.asunto;
    cuerpo.value = nueva.cuerpo;
    disparador.value = valorDe(nueva);
  }
);

const cambio = computed(
  () =>
    asunto.value !== props.plantilla.asunto ||
    cuerpo.value !== props.plantilla.cuerpo ||
    disparador.value !== valorDe(props.plantilla)
);

const titulo = computed(() => etiquetaDe(t, props.plantilla));
const ayuda = computed(() => ayudaDe(t, disparador.value));

const guardar = () => {
  if (!cambio.value) return;
  emit('guardar', {
    id: props.plantilla.id,
    data: {
      asunto: asunto.value,
      cuerpo: cuerpo.value,
      ...atributosDe(disparador.value),
    },
  });
};
</script>

<template>
  <div
    class="border rounded-lg border-n-weak"
    :class="plantilla.activo ? '' : 'opacity-60'"
    :data-testid="`card-plantilla-${plantilla.id}`"
  >
    <button
      type="button"
      data-testid="encabezado-plantilla"
      class="flex items-center w-full gap-3 p-4 text-start bg-transparent border-0 rounded-lg cursor-pointer hover:bg-n-alpha-1"
      :aria-expanded="abierta"
      @click="abierta = !abierta"
    >
      <span
        class="i-lucide-chevron-right size-4 shrink-0 text-n-slate-10 transition-transform"
        :class="{ 'rotate-90': abierta }"
      />
      <span class="flex flex-col flex-1 min-w-0 gap-0.5">
        <span class="text-base font-medium text-n-slate-12">
          {{ titulo }}
        </span>
        <span class="text-sm truncate text-n-slate-11">
          {{ plantilla.asunto }}
        </span>
      </span>
      <span
        v-if="cambio"
        data-testid="sin-guardar"
        class="text-xs text-n-amber-11 shrink-0"
      >
        {{ t('TICKETS.CORREOS.SIN_GUARDAR') }}
      </span>
      <span
        class="px-2 py-0.5 text-xs font-medium rounded-md shrink-0"
        :class="
          plantilla.activo
            ? 'bg-n-teal-3 text-n-teal-11'
            : 'bg-n-slate-3 text-n-slate-11'
        "
      >
        {{
          plantilla.activo
            ? t('TICKETS.CORREOS.ACTIVA')
            : t('TICKETS.CORREOS.INACTIVA')
        }}
      </span>
    </button>

    <div
      v-if="abierta"
      data-testid="contenido-plantilla"
      class="flex flex-col gap-3 px-4 pb-4"
    >
      <div class="flex flex-col gap-1 text-sm">
        <span class="font-medium text-n-slate-12">
          {{ t('TICKETS.CORREOS.DISPARADOR') }}
        </span>
        <Select
          v-if="esAdmin"
          v-model="disparador"
          data-testid="select-disparador"
          :groups="gruposDisparador"
          :aria-label="t('TICKETS.CORREOS.DISPARADOR')"
        />
        <span v-else data-testid="texto-disparador" class="text-n-slate-11">
          {{ titulo }}
        </span>
        <span class="text-xs text-n-slate-10">{{ ayuda }}</span>
      </div>

      <label class="flex flex-col gap-1 text-sm">
        <span class="font-medium text-n-slate-12">
          {{ t('TICKETS.CORREOS.ASUNTO') }}
        </span>
        <input
          v-model="asunto"
          :disabled="!esAdmin"
          data-testid="input-asunto"
          class="p-2 text-sm border rounded border-n-weak bg-n-alpha-black1"
        />
      </label>

      <Editor
        v-model="cuerpo"
        data-testid="editor-cuerpo"
        :editor-key="`plantilla-correo-${plantilla.id}`"
        :label="t('TICKETS.CORREOS.CUERPO')"
        channel-type="Context::Default"
        :disabled="!esAdmin"
        :focus-on-mount="false"
        :enable-canned-responses="false"
        :show-character-count="false"
        :max-length="0"
      />
      <p class="mb-0 text-xs text-n-slate-10">
        {{ t('TICKETS.CORREOS.CUERPO_AYUDA') }}
      </p>

      <div class="flex flex-wrap gap-2">
        <Button
          sm
          faded
          data-testid="btn-previa"
          :label="t('TICKETS.CORREOS.VISTA_PREVIA')"
          @click="emit('previsualizar', { id: plantilla.id, asunto, cuerpo })"
        />
        <template v-if="esAdmin">
          <Button
            sm
            data-testid="btn-guardar"
            :disabled="!cambio"
            :label="t('TICKETS.CORREOS.GUARDAR')"
            @click="guardar"
          />
          <Button
            sm
            faded
            data-testid="btn-prueba"
            :label="t('TICKETS.CORREOS.ENVIAR_PRUEBA')"
            @click="emit('prueba', plantilla.id)"
          />
          <Button
            sm
            ghost
            data-testid="btn-alternar-activo"
            :label="
              plantilla.activo
                ? t('TICKETS.CORREOS.DESACTIVAR')
                : t('TICKETS.CORREOS.ACTIVAR')
            "
            @click="emit('alternarActivo', plantilla)"
          />
          <ConfirmButton
            size="sm"
            variant="ghost"
            color="ruby"
            class="ms-auto"
            data-testid="btn-eliminar"
            icon="i-lucide-trash-2"
            :label="t('TICKETS.CORREOS.ELIMINAR')"
            :confirm-label="t('TICKETS.CORREOS.ELIMINAR_CONFIRMAR')"
            @click="emit('eliminar', plantilla)"
          />
        </template>
      </div>
    </div>
  </div>
</template>
