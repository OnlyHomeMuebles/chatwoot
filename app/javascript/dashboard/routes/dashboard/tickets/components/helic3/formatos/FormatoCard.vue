<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import VersionesFormato from './VersionesFormato.vue';

// FMT-03: tarjeta de un formato. Es de PRESENTACION: no habla con el store, solo
// emite eventos (subir/activar/descartar/descargar/previsualizar) al panel.
const props = defineProps({
  formato: { type: Object, required: true },
  esAdmin: { type: Boolean, default: false },
  // FMT-10: errores del ultimo rechazo y su motivo (archivo, ilegible, tiempo_agotado,
  // marcadores); solo 'marcadores' lleva el titulo «Marcadores no reconocidos».
  errores: { type: Array, default: () => [] },
  // sin motivo (p. ej. el 422 de choque de versiones) no se pone titulo.
  motivo: { type: String, default: null },
  subiendo: { type: Boolean, default: false },
});
const emit = defineEmits([
  'subir',
  'activar',
  'descartar',
  'descargar',
  'previsualizar',
  'desactivar',
  'reactivar',
  'eliminar',
]);
const { t } = useI18n();

const archivoRef = ref(null);
const dialogoActivar = ref(null);
const ventanaVersiones = ref(null);
const versionPorActivar = ref(null);
const dialogoDesactivar = ref(null);
const dialogoEliminar = ref(null);
// FMT-14: confirmacion estilo GitHub. El boton de eliminar se habilita solo
// cuando el admin escribe el codigo EXACTO del formato.
const codigoEscrito = ref('');

const activa = computed(() =>
  props.formato.versiones.find(
    version => version.id === props.formato.activa_id
  )
);
const borrador = computed(() =>
  props.formato.versiones.find(version => version.estado === 'borrador')
);

// FMT-09/FMT-14: por que un formato desactivado no se puede eliminar ('' si se
// puede). Desde FMT-14 un formato de fabrica SIN uso si se elimina; solo lo frena
// haber generado documentos (se conservan como constancia).
const noEliminable = computed(() => {
  const n = props.formato.documentos_generados;
  return n ? t('TICKETS.FORMATOS.CON_DOCUMENTOS', { n }) : '';
});

// avisa que procesos se quedan sin formato sugerido.
const avisoEliminar = computed(() => {
  const procesos = props.formato.procesos_sugeridos || [];
  const aviso = t('TICKETS.FORMATOS.ELIMINAR_CONFIRMACION', {
    nombre: props.formato.nombre,
  });
  if (!procesos.length) return aviso;
  return `${aviso} ${t('TICKETS.FORMATOS.ELIMINAR_PROCESOS', {
    procesos: procesos.join(', '),
  })}`;
});

const abrirSelector = () => archivoRef.value.click();

const alElegirArchivo = event => {
  const [archivo] = event.target.files;
  event.target.value = '';
  if (archivo) emit('subir', { formato: props.formato, archivo });
};

// FMT-13: dice que pasara con la version que hoy esta activa (regla de FMT-11).
const avisoActivar = computed(() => {
  const n = versionPorActivar.value?.version;
  if (!activa.value) return t('TICKETS.FORMATOS.ACTIVAR_PRIMERA', { n });
  const { version: actual, documentos } = activa.value;
  return documentos
    ? t('TICKETS.FORMATOS.ACTIVAR_RETIRA', { n, actual, documentos })
    : t('TICKETS.FORMATOS.ACTIVAR_ELIMINA', { n, actual });
});

const pedirActivar = version => {
  versionPorActivar.value = version;
  dialogoActivar.value?.open();
};

const confirmarActivar = () => {
  emit('activar', versionPorActivar.value.id);
  dialogoActivar.value?.close();
  ventanaVersiones.value?.close();
};

const confirmarDesactivar = () => {
  emit('desactivar', props.formato.id);
  dialogoDesactivar.value?.close();
};

// FMT-14: cada apertura empieza con el input vacio (y el boton deshabilitado), para
// que un codigo escrito en una apertura anterior no habilite Eliminar sin releer el aviso.
const abrirEliminar = () => {
  codigoEscrito.value = '';
  dialogoEliminar.value?.open();
};

const confirmarEliminar = () => {
  emit('eliminar', {
    id: props.formato.id,
    confirmacion: codigoEscrito.value,
  });
  codigoEscrito.value = '';
  dialogoEliminar.value?.close();
};
</script>

<template>
  <div
    class="flex flex-col gap-2 p-4 border border-n-weak rounded-lg"
    :data-testid="`card-${formato.codigo}`"
  >
    <h3 class="flex items-center gap-2 text-base font-medium text-n-slate-12">
      {{ formato.nombre }}
      <span
        v-if="!formato.activo"
        data-testid="badge-desactivado"
        class="px-1.5 py-0.5 text-xs rounded bg-n-slate-3 text-n-slate-11"
      >
        {{ t('TICKETS.FORMATOS.DESACTIVADO_BADGE') }}
      </span>
    </h3>

    <p v-if="activa" class="text-sm text-n-slate-11">
      {{ t('TICKETS.FORMATOS.VERSION_ACTIVA', { version: activa.version }) }}
    </p>
    <p v-else data-testid="sin-plantilla" class="text-sm text-n-ruby-11">
      {{ t('TICKETS.FORMATOS.SIN_PLANTILLA') }}
    </p>

    <ul
      v-if="errores.length"
      data-testid="desconocidos"
      class="text-sm text-n-ruby-11"
    >
      <li v-if="motivo === 'marcadores'">
        {{ t('TICKETS.FORMATOS.DESCONOCIDOS') }}
      </li>
      <li v-for="error in errores" :key="error">{{ error }}</li>
    </ul>

    <div class="flex flex-wrap gap-2">
      <Button
        v-if="activa"
        sm
        faded
        data-testid="btn-previa"
        :label="t('TICKETS.FORMATOS.VISTA_PREVIA')"
        @click="emit('previsualizar', activa.id)"
      />
      <Button
        v-if="activa"
        sm
        faded
        data-testid="btn-descargar"
        :label="t('TICKETS.FORMATOS.DESCARGAR')"
        @click="emit('descargar', activa.id)"
      />
      <Button
        v-if="formato.versiones.length > 1"
        sm
        faded
        data-testid="btn-versiones"
        :label="
          t('TICKETS.FORMATOS.VERSIONES.VER', { n: formato.versiones.length })
        "
        @click="ventanaVersiones.open()"
      />
      <template v-if="esAdmin">
        <Button
          sm
          data-testid="btn-subir"
          :label="
            subiendo
              ? t('TICKETS.FORMATOS.SUBIENDO')
              : t('TICKETS.FORMATOS.SUBIR')
          "
          :is-loading="subiendo"
          :disabled="subiendo"
          @click="abrirSelector"
        />
        <Button
          v-if="borrador"
          sm
          ruby
          data-testid="btn-activar"
          :label="t('TICKETS.FORMATOS.ACTIVAR')"
          @click="pedirActivar(borrador)"
        />
        <Button
          v-if="borrador"
          sm
          ghost
          data-testid="btn-descartar"
          :label="t('TICKETS.FORMATOS.DESCARTAR')"
          @click="emit('descartar', borrador.id)"
        />
        <Button
          v-if="formato.activo"
          sm
          ghost
          data-testid="btn-desactivar"
          :label="t('TICKETS.FORMATOS.DESACTIVAR')"
          @click="dialogoDesactivar.open()"
        />
        <Button
          v-else
          sm
          faded
          data-testid="btn-reactivar"
          :label="t('TICKETS.FORMATOS.REACTIVAR')"
          @click="emit('reactivar', formato.id)"
        />
        <Button
          v-if="!formato.activo && !noEliminable"
          sm
          ghost
          ruby
          data-testid="btn-eliminar"
          :label="t('TICKETS.FORMATOS.ELIMINAR')"
          @click="abrirEliminar"
        />
      </template>
    </div>

    <p
      v-if="esAdmin && !formato.activo && noEliminable"
      data-testid="no-eliminable"
      class="mb-0 text-sm text-n-slate-11"
    >
      {{ noEliminable }}
    </p>

    <input
      ref="archivoRef"
      type="file"
      accept=".docx"
      class="hidden"
      data-testid="input-archivo"
      @change="alElegirArchivo"
    />

    <!-- antes de dialogoActivar: su confirmacion se abre encima de esta ventana. -->
    <VersionesFormato
      ref="ventanaVersiones"
      :formato="formato"
      :es-admin="esAdmin"
      @activar="pedirActivar"
      @descartar="emit('descartar', $event)"
      @descargar="emit('descargar', $event)"
      @previsualizar="emit('previsualizar', $event)"
    />

    <Dialog
      ref="dialogoActivar"
      type="alert"
      :title="t('TICKETS.FORMATOS.ACTIVAR')"
      :description="avisoActivar"
      :confirm-button-label="t('TICKETS.FORMATOS.ACTIVAR')"
      @confirm="confirmarActivar"
    />

    <Dialog
      ref="dialogoDesactivar"
      type="alert"
      :title="t('TICKETS.FORMATOS.DESACTIVAR')"
      :description="t('TICKETS.FORMATOS.DESACTIVAR_CONFIRMACION')"
      :confirm-button-label="t('TICKETS.FORMATOS.DESACTIVAR')"
      @confirm="confirmarDesactivar"
    />

    <Dialog
      ref="dialogoEliminar"
      type="alert"
      :title="t('TICKETS.FORMATOS.ELIMINAR')"
      :description="avisoEliminar"
      :confirm-button-label="t('TICKETS.FORMATOS.ELIMINAR')"
      :disable-confirm-button="codigoEscrito !== formato.codigo"
      @confirm="confirmarEliminar"
    >
      <label class="flex flex-col gap-1.5 text-sm text-n-slate-11">
        <span>
          {{
            t('TICKETS.FORMATOS.ELIMINAR_ESCRIBE_CODIGO', {
              codigo: formato.codigo,
            })
          }}
        </span>
        <input
          v-model="codigoEscrito"
          data-testid="input-confirmacion"
          type="text"
          autocomplete="off"
          spellcheck="false"
          class="w-full px-3 py-2 text-sm border rounded-lg outline-none bg-n-alpha-black1 border-n-weak text-n-slate-12 focus:border-n-brand"
        />
      </label>
    </Dialog>
  </div>
</template>
