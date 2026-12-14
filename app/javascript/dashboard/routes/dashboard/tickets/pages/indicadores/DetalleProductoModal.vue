<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TablaIndicador from 'dashboard/components-next/helic3/TablaIndicador.vue';
import IndicadoresAPI from 'dashboard/api/helic3/indicadores';
import { fechaDMY } from 'dashboard/helper/helic3/fecha';

// IND-24: "Detalle: {producto}" del Dash CX -- cada garantía del producto, con
// los filtros de la pestaña. "Ver caso" abre el expediente (no la
// conversación), así funciona también en los casos migrados.
const props = defineProps({
  // filtros de la pestaña, sin el producto
  filtros: { type: Object, required: true },
});

const { t } = useI18n();
const route = useRoute();

const dialogRef = ref(null);
const producto = ref('');
const filas = ref([]);
const cargando = ref(false);

const abrir = async nombre => {
  producto.value = nombre;
  filas.value = [];
  cargando.value = true;
  dialogRef.value.open();
  try {
    const { data } = await IndicadoresAPI.garantiasProducto({
      ...props.filtros,
      producto: nombre,
    });
    filas.value = data.detalle;
  } catch (error) {
    useAlert(t('HELIC3_INDICADORES.GARANTIAS.PRODUCT_DETAIL_ERROR'));
  } finally {
    cargando.value = false;
  }
};

defineExpose({ abrir });

const columnas = computed(() => [
  { clave: 'fecha', etiqueta: t('HELIC3_INDICADORES.GARANTIAS.DATE_COLUMN') },
  {
    clave: 'motivo',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.MOTIVE_COLUMN'),
  },
  {
    clave: 'detalle',
    etiqueta: t('HELIC3_INDICADORES.GARANTIAS.DETAIL_COLUMN'),
  },
  { clave: 'etapa', etiqueta: t('HELIC3_INDICADORES.GARANTIAS.STAGE_COLUMN') },
  { clave: 'caso', etiqueta: '' },
]);

const ETAPAS = computed(() => ({
  solucionada: t('HELIC3_INDICADORES.GARANTIAS.CASES.STAGE_SOLUCIONADA'),
  en_gestion: t('HELIC3_INDICADORES.GARANTIAS.CASES.STAGE_EN_GESTION'),
}));

const expedienteDe = fila => ({
  name: 'helic3_pqr_detail',
  params: { accountId: route.params.accountId, id: fila.ticket_id },
});
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="3xl"
    overflow-y-auto
    :title="
      t('HELIC3_INDICADORES.GARANTIAS.PRODUCT_DETAIL_TITLE', { producto })
    "
    :show-confirm-button="false"
    :cancel-button-label="t('HELIC3_INDICADORES.GARANTIAS.CLOSE')"
  >
    <div v-if="cargando" class="flex justify-center py-8">
      <Spinner :size="24" />
    </div>
    <div v-else class="max-h-[60vh] overflow-y-auto">
      <p class="mb-3 text-xs text-n-slate-11">
        {{ t('HELIC3_INDICADORES.GARANTIAS.COUNT') }}:
        <strong class="tabular-nums text-n-slate-12">{{ filas.length }}</strong>
      </p>
      <TablaIndicador :columnas="columnas" :filas="filas" clave-fila="id">
        <template #celda-fecha="{ fila }">
          {{ fechaDMY(fila.fecha) }}
        </template>
        <template #celda-motivo="{ fila }">
          {{ fila.motivo || t('HELIC3_INDICADORES.GARANTIAS.NO_MOTIVE') }}
        </template>
        <template #celda-detalle="{ fila }">
          {{ fila.detalle || t('HELIC3_INDICADORES.GARANTIAS.NO_DETAIL') }}
        </template>
        <template #celda-etapa="{ fila }">
          {{ ETAPAS[fila.etapa] }}
        </template>
        <template #celda-caso="{ fila }">
          <router-link
            :to="expedienteDe(fila)"
            class="whitespace-nowrap text-n-brand hover:underline"
          >
            #{{ fila.numero_radicado }}
            {{ t('HELIC3_INDICADORES.GARANTIAS.CASES.VIEW_CASE') }}
          </router-link>
        </template>
      </TablaIndicador>
    </div>
  </Dialog>
</template>
