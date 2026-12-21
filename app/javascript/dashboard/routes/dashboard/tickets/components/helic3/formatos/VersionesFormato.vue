<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';

// FMT-13: ventana con todas las versiones de un formato. Es de PRESENTACION, como
// FormatoCard: solo emite. Una version con documentos nunca se puede eliminar.
defineProps({
  formato: { type: Object, required: true },
  esAdmin: { type: Boolean, default: false },
});
const emit = defineEmits([
  'activar',
  'descartar',
  'descargar',
  'previsualizar',
]);
const { t } = useI18n();

const dialogRef = ref(null);
const fecha = valor => new Date(valor).toLocaleDateString();

const open = () => dialogRef.value?.open();
const close = () => dialogRef.value?.close();

// la vista previa se pinta en el panel, detras de esta ventana.
const previsualizar = id => {
  close();
  emit('previsualizar', id);
};

defineExpose({ open, close });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="2xl"
    overflow-y-auto
    :title="t('TICKETS.FORMATOS.VERSIONES.TITULO', { nombre: formato.nombre })"
    :cancel-button-label="t('TICKETS.FORMATOS.VERSIONES.CERRAR')"
    :show-confirm-button="false"
  >
    <ul class="flex flex-col gap-3 mb-0">
      <li
        v-for="version in formato.versiones"
        :key="version.id"
        :data-testid="`version-${version.version}`"
        class="flex flex-col gap-2 p-3 border rounded-lg border-n-weak"
      >
        <div class="flex items-center gap-2 font-medium text-n-slate-12">
          {{ t('TICKETS.FORMATOS.VERSIONES.VERSION', { n: version.version }) }}
          <span
            class="px-1.5 py-0.5 text-xs font-normal rounded bg-n-slate-3 text-n-slate-11"
          >
            {{
              t(
                `TICKETS.FORMATOS.VERSIONES.ESTADO_${version.estado.toUpperCase()}`
              )
            }}
          </span>
        </div>
        <p class="mb-0 text-sm text-n-slate-11">
          {{
            t('TICKETS.FORMATOS.VERSIONES.SUBIDA', {
              nombre: version.subido_por || '—',
              fecha: fecha(version.subida_at),
            })
          }}
        </p>
        <p class="mb-0 text-sm text-n-slate-11">
          {{
            t('TICKETS.FORMATOS.VERSIONES.DOCUMENTOS', {
              n: version.documentos,
            })
          }}
        </p>
        <div class="flex flex-wrap gap-2">
          <Button
            sm
            faded
            type="button"
            data-testid="version-previa"
            :label="t('TICKETS.FORMATOS.VISTA_PREVIA')"
            @click="previsualizar(version.id)"
          />
          <Button
            sm
            faded
            type="button"
            data-testid="version-descargar"
            :label="t('TICKETS.FORMATOS.DESCARGAR')"
            @click="emit('descargar', version.id)"
          />
          <Button
            v-if="esAdmin && version.estado !== 'activa'"
            sm
            type="button"
            data-testid="version-activar"
            :label="
              version.estado === 'retirada'
                ? t('TICKETS.FORMATOS.VERSIONES.VOLVER')
                : t('TICKETS.FORMATOS.ACTIVAR')
            "
            @click="emit('activar', version)"
          />
          <Button
            v-if="esAdmin && version.estado === 'borrador'"
            sm
            ghost
            type="button"
            data-testid="version-descartar"
            :label="t('TICKETS.FORMATOS.DESCARTAR')"
            @click="emit('descartar', version.id)"
          />
        </div>
      </li>
    </ul>
  </Dialog>
</template>
