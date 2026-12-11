<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ConfirmButton from 'dashboard/components-next/button/ConfirmButton.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import { useCargasStore } from 'dashboard/store/helic3/cargas';

// IND-03 (parcial): "Carga de Datos". IND-27: Facturas y Devoluciones (el
// Excel de devoluciones de dinero de Pedro) tienen parser; Garantías y
// Peticiones se muestran deshabilitadas (decisión D4, IND-29).
const { t } = useI18n();
const cargasStore = useCargasStore();

const cargando = computed(() => cargasStore.getUIFlags.isFetching);
const subiendo = computed(() => cargasStore.getUIFlags.isSubiendo);
const cargas = computed(() => cargasStore.getCargas);

const TIPOS = [
  { value: 'facturas', label: 'FACTURAS', disponible: true },
  { value: 'garantias', label: 'GARANTIAS', disponible: false },
  { value: 'peticiones', label: 'PETICIONES', disponible: false },
  { value: 'devoluciones', label: 'DEVOLUCIONES', disponible: true },
];
// Tabs de tipo (estilo Dash CX): los que aún no tienen parser (IND-04) quedan
// deshabilitados, con un title que explica por qué, en vez de desaparecer.
const tiposTab = computed(() =>
  TIPOS.map(tipo => ({
    value: tipo.value,
    label: t(`HELIC3_INDICADORES.CARGA.TIPO_${tipo.label}`),
    disabled: !tipo.disponible,
    pendiente: tipo.disponible
      ? null
      : t('HELIC3_INDICADORES.CARGA.TIPO_PENDIENTE', {
          tipo: t(`HELIC3_INDICADORES.CARGA.TIPO_${tipo.label}`),
        }),
  }))
);

// Orden y valor por defecto como el Dash CX (IND-20): Sobrescribir / Actualizar.
const MODOS = [
  { value: 'sobrescribir', label: 'MODE_SOBRESCRIBIR' },
  { value: 'anexar', label: 'MODE_ANEXAR' },
];

const ANIO_ACTUAL = new Date().getFullYear();
// IND-27: el Excel de devoluciones no trae año; se elige aquí (el actual por
// defecto) y "Sobrescribir" reemplaza los meses de ese año que trae el archivo.
const anioOptions = Array.from({ length: 5 }, (_, i) => ({
  value: ANIO_ACTUAL - i,
  label: String(ANIO_ACTUAL - i),
}));

const tipo = ref('facturas');
const modo = ref('sobrescribir');
const anio = ref(ANIO_ACTUAL);
const esDevoluciones = computed(() => tipo.value === 'devoluciones');
const archivo = ref(null);
const inputArchivo = ref(null);
const dialogoConfirmar = ref(null);

const COLUMNAS_REQUERIDAS = {
  facturas: ['Nro documento', 'Desc. C.O.', 'Fecha', 'Valor subtotal'],
  devoluciones: [
    'NOMBRE',
    'VALOR DE DEVOLUCION',
    'MES DE DEVOLUCION',
    'MES DE FACTURACION',
    'TIENDA',
    'MOTIVO',
  ],
};
const columnasRequeridas = computed(
  () => COLUMNAS_REQUERIDAS[tipo.value] || []
);

const arrastrando = ref(false);

// IND-20: al elegir el archivo se valida en el servidor (registros y columnas)
// antes de dejar procesarlo, como el Dash CX. `intentoValidacion` descarta la
// respuesta de un archivo que ya se cambió por otro.
const validacion = ref(null);
const validando = ref(false);
const errorValidacion = ref('');
let intentoValidacion = 0;

const limpiarArchivo = () => {
  intentoValidacion += 1;
  archivo.value = null;
  validacion.value = null;
  validando.value = false;
  errorValidacion.value = '';
  if (inputArchivo.value) inputArchivo.value.value = '';
};

const elegirArchivo = async nuevo => {
  limpiarArchivo();
  if (!nuevo) return;
  archivo.value = nuevo;
  validando.value = true;
  const intento = intentoValidacion;
  try {
    const resultado = await cargasStore.validarArchivo({
      tipo: tipo.value,
      archivo: nuevo,
    });
    if (intento === intentoValidacion) validacion.value = resultado;
  } catch (error) {
    if (intento === intentoValidacion) {
      errorValidacion.value =
        error.response?.data?.error || t('HELIC3_INDICADORES.CARGA.ERROR');
    }
  } finally {
    if (intento === intentoValidacion) validando.value = false;
  }
};

// La validación depende del tipo: otro tipo pide elegir el archivo de nuevo.
watch(tipo, () => limpiarArchivo());

const onArchivoSeleccionado = evento => {
  elegirArchivo(evento.target.files[0] || null);
};

// Arrastrar y soltar (estilo Dash CX). Solo se queda con el primer archivo; el
// backend valida extensión y contenido.
const onDrop = evento => {
  arrastrando.value = false;
  elegirArchivo(evento.dataTransfer?.files?.[0] || null);
};

const faltanColumnas = computed(() => validacion.value?.faltantes?.length > 0);
const puedeProcesar = computed(
  () =>
    !!validacion.value &&
    !faltanColumnas.value &&
    !validando.value &&
    !subiendo.value
);
const listar = columnas => columnas.join(', ');
const tituloConfirmar = computed(() => {
  const cantidad = validacion.value?.registros ?? 0;
  const params = { cantidad: cantidad.toLocaleString() };
  return esDevoluciones.value
    ? t(
        'HELIC3_INDICADORES.CARGA.CONFIRMAR_TITULO_DEVOLUCIONES',
        params,
        cantidad
      )
    : t('HELIC3_INDICADORES.CARGA.CONFIRMAR_TITULO', params, cantidad);
});
const etiquetaModo = computed(() =>
  t(`HELIC3_INDICADORES.CARGA.${MODOS.find(m => m.value === modo.value).label}`)
);

// Resultado de la última carga de esta sesión, leído del historial (que se
// refresca solo mientras esté "procesando").
const ultimaCargaId = ref(null);
const ultimaCarga = computed(() =>
  cargas.value.find(carga => carga.id === ultimaCargaId.value)
);

const procesar = async () => {
  dialogoConfirmar.value?.close();
  try {
    const carga = await cargasStore.subirArchivo({
      tipo: tipo.value,
      modo: modo.value,
      archivo: archivo.value,
      anio: esDevoluciones.value ? anio.value : null,
    });
    ultimaCargaId.value = carga.id;
    limpiarArchivo();
  } catch (error) {
    const mensaje =
      error.response?.data?.error || t('HELIC3_INDICADORES.CARGA.ERROR');
    useAlert(mensaje);
  }
};

onMounted(() => cargasStore.fetchCargas());

// IND-03 (parcial), revision de Jhan (PR #140): el archivo se procesa en un
// job por fuera de la peticion -- la carga queda "procesando" en la respuesta
// inmediata. Mientras haya alguna asi en el historial, se refresca sola cada
// pocos segundos; apenas ninguna sigue "procesando" el polling se detiene.
//
// Tope de intentos (visto en vivo, no hipotetico): un job puede perderse entre
// que se encola y que Sidekiq lo recoge (hiccup de Redis, deploy a mitad de
// proceso) y la carga queda "procesando" para siempre -- sin tope, la pantalla
// quedaria parpadeando sin parar. A los ~2 minutos se rinde solo.
const hayCargaProcesando = computed(() =>
  cargas.value.some(carga => carga.estado === 'procesando')
);
const POLL_MS = 4000;
const POLL_MAX_INTENTOS = 30;
let intervalo = null;
let intentos = 0;
const detenerPolling = () => {
  if (!intervalo) return;
  clearInterval(intervalo);
  intervalo = null;
  intentos = 0;
};
const iniciarPollingSiHaceFalta = () => {
  if (intervalo || !hayCargaProcesando.value) return;
  intervalo = setInterval(async () => {
    intentos += 1;
    await cargasStore.fetchCargas();
    if (!hayCargaProcesando.value || intentos >= POLL_MAX_INTENTOS) {
      detenerPolling();
    }
  }, POLL_MS);
};
watch(hayCargaProcesando, activo => {
  if (activo) iniciarPollingSiHaceFalta();
  else detenerPolling();
});
onMounted(iniciarPollingSiHaceFalta);
onBeforeUnmount(detenerPolling);

// Errores por fila (CA4): colapsados por defecto, el admin los despliega solo
// si le interesa revisar que fallo. Un Set de ids en vez de un campo en cada
// carga -- la lista la sigue dictando el store, esto es puro estado de UI.
const expandidas = ref(new Set());
const alternarErrores = cargaId => {
  const copia = new Set(expandidas.value);
  if (copia.has(cargaId)) {
    copia.delete(cargaId);
  } else {
    copia.add(cargaId);
  }
  expandidas.value = copia;
};

// El backend rechaza (422) borrar una carga que ya tiene facturas
// insertadas -- son datos reales, no se van solo porque se limpie el
// historial. ConfirmButton ya pide la confirmacion (dos clics); aqui solo
// se maneja el estado de carga y el error que puede volver del backend.
const borrando = ref(new Set());
const borrarCarga = async carga => {
  borrando.value = new Set(borrando.value).add(carga.id);
  try {
    await cargasStore.eliminarCarga(carga.id);
  } catch (error) {
    const mensaje =
      error.response?.data?.error || t('HELIC3_INDICADORES.CARGA.DELETE_ERROR');
    useAlert(mensaje);
  } finally {
    const copia = new Set(borrando.value);
    copia.delete(carga.id);
    borrando.value = copia;
  }
};
</script>

<template>
  <div class="flex flex-col gap-6">
    <!-- Formulario de carga -->
    <div class="p-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1">
      <p class="font-semibold text-n-slate-12">
        {{ t('HELIC3_INDICADORES.CARGA.TITLE') }}
      </p>
      <p class="mt-1 mb-4 text-xs text-n-slate-11">
        {{ t('HELIC3_INDICADORES.CARGA.SUBTITLE') }}
      </p>

      <!-- Tipo: pestañas (mismo estilo que la barra de Indicadores) -->
      <nav
        role="tablist"
        :aria-label="t('HELIC3_INDICADORES.CARGA.TYPE_LABEL')"
        class="flex flex-wrap gap-4 mb-4 border-b border-n-weak"
      >
        <button
          v-for="tt in tiposTab"
          :key="tt.value"
          type="button"
          role="tab"
          :disabled="tt.disabled"
          :aria-selected="tipo === tt.value"
          :title="tt.pendiente || undefined"
          class="px-1 py-3 text-sm border-b-2 disabled:opacity-40 disabled:cursor-not-allowed"
          :class="
            tipo === tt.value
              ? 'border-n-blue-9 text-n-blue-11 font-medium'
              : 'border-transparent text-n-slate-11 hover:text-n-slate-12'
          "
          @click="tipo = tt.value"
        >
          {{ tt.label }}
        </button>
      </nav>

      <!-- Modo de duplicados: opciones -->
      <p class="mb-1.5 text-xs font-medium text-n-slate-11">
        {{ t('HELIC3_INDICADORES.CARGA.MODE_LABEL') }}
      </p>
      <div class="flex flex-wrap gap-4 mb-4">
        <label
          v-for="m in MODOS"
          :key="m.value"
          class="flex items-center gap-2 text-sm cursor-pointer text-n-slate-12"
        >
          <input
            v-model="modo"
            type="radio"
            :value="m.value"
            class="accent-n-blue-9"
          />
          {{ t(`HELIC3_INDICADORES.CARGA.${m.label}`) }}
        </label>
      </div>

      <!-- IND-27: año del Excel de devoluciones y la nota del Dash CX sobre el encabezado -->
      <div v-if="esDevoluciones" class="mb-4 space-y-3">
        <div class="max-w-[12rem] space-y-1.5">
          <label class="block text-xs font-medium text-n-slate-11">
            {{ t('HELIC3_INDICADORES.CARGA.YEAR_LABEL') }}
          </label>
          <Select
            v-model="anio"
            :options="anioOptions"
            :aria-label="t('HELIC3_INDICADORES.CARGA.YEAR_LABEL')"
          />
        </div>
        <p class="text-xs text-n-slate-11">
          {{ t('HELIC3_INDICADORES.CARGA.DEVOLUCIONES_NOTA') }}
        </p>
      </div>

      <!-- Columnas requeridas: etiquetas -->
      <div v-if="columnasRequeridas.length" class="mb-4">
        <p class="mb-1.5 text-xs font-medium text-n-slate-11">
          {{ t('HELIC3_INDICADORES.CARGA.REQUIRED_COLUMNS') }}
        </p>
        <div class="flex flex-wrap gap-2">
          <span
            v-for="col in columnasRequeridas"
            :key="col"
            class="px-2 py-1 text-xs rounded-md bg-n-alpha-2 text-n-slate-12"
          >
            {{ col }}
          </span>
        </div>
      </div>

      <!-- Archivo: ficha del archivo elegido, o zona de arrastrar y soltar -->
      <div
        v-if="archivo"
        class="flex items-center gap-3 px-4 py-3 rounded-xl outline outline-1 outline-n-weak bg-n-alpha-1"
      >
        <Icon icon="i-lucide-file-spreadsheet" class="size-6 text-n-slate-10" />
        <div class="flex flex-col min-w-0 grow">
          <span class="text-sm truncate text-n-slate-12">
            {{ archivo.name }}
          </span>
          <span class="text-xs text-n-slate-11">
            <template v-if="validando">
              {{ t('HELIC3_INDICADORES.CARGA.VALIDANDO') }}
            </template>
            <template v-else-if="validacion">
              {{
                t(
                  'HELIC3_INDICADORES.CARGA.REGISTROS',
                  { cantidad: validacion.registros.toLocaleString() },
                  validacion.registros
                )
              }}
            </template>
          </span>
        </div>
        <Spinner v-if="validando" :size="16" />
        <Button
          icon="i-lucide-x"
          variant="ghost"
          color="slate"
          size="xs"
          :aria-label="t('HELIC3_INDICADORES.CARGA.QUITAR_ARCHIVO')"
          :title="t('HELIC3_INDICADORES.CARGA.QUITAR_ARCHIVO')"
          @click="limpiarArchivo"
        />
      </div>
      <label
        v-else
        class="flex flex-col items-center justify-center gap-2 px-4 py-8 text-center border border-dashed cursor-pointer rounded-xl transition-colors"
        :class="
          arrastrando
            ? 'border-n-blue-9 bg-n-alpha-2'
            : 'border-n-weak bg-n-alpha-1 hover:border-n-blue-9'
        "
        @dragover.prevent="arrastrando = true"
        @dragleave.prevent="arrastrando = false"
        @drop.prevent="onDrop"
      >
        <Icon icon="i-lucide-folder-up" class="size-8 text-n-slate-10" />
        <span class="text-sm text-n-slate-12">
          {{ t('HELIC3_INDICADORES.CARGA.DROPZONE') }}
        </span>
        <span class="text-xs text-n-slate-10">
          {{ t('HELIC3_INDICADORES.CARGA.DROPZONE_HINT') }}
        </span>
        <input
          ref="inputArchivo"
          type="file"
          accept=".xlsx,.csv,.txt"
          class="hidden"
          @change="onArchivoSeleccionado"
        />
      </label>

      <!-- Validación: columnas faltantes (no deja procesar) o error al leer -->
      <div
        v-if="faltanColumnas"
        class="flex flex-col gap-1 p-3 mt-3 text-xs rounded-lg bg-n-ruby-2 text-n-ruby-11"
      >
        <p class="font-medium">
          {{
            t('HELIC3_INDICADORES.CARGA.FALTANTES', {
              columnas: listar(validacion.faltantes),
            })
          }}
        </p>
        <p v-if="validacion.encontradas.length">
          {{
            t('HELIC3_INDICADORES.CARGA.ENCONTRADAS', {
              columnas: listar(validacion.encontradas),
            })
          }}
        </p>
        <p>
          {{
            t('HELIC3_INDICADORES.CARGA.CABECERA', {
              columnas: listar(validacion.cabecera),
            })
          }}
        </p>
      </div>
      <p
        v-else-if="errorValidacion"
        class="p-3 mt-3 text-xs rounded-lg bg-n-ruby-2 text-n-ruby-11"
      >
        {{ errorValidacion }}
      </p>

      <Button
        class="w-full mt-4"
        :label="t('HELIC3_INDICADORES.CARGA.PROCESAR')"
        icon="i-lucide-upload"
        :is-loading="subiendo"
        :disabled="!puedeProcesar"
        @click="dialogoConfirmar.open()"
      />

      <!-- Resultado de la última carga, con el texto del Dash CX -->
      <p
        v-if="ultimaCarga"
        class="mt-3 text-sm"
        :class="{
          'text-n-slate-11': ultimaCarga.estado === 'procesando',
          'text-n-teal-11': ultimaCarga.estado === 'completado',
          'text-n-ruby-11': ultimaCarga.estado === 'fallido',
        }"
      >
        <template v-if="ultimaCarga.estado === 'procesando'">
          {{
            t('HELIC3_INDICADORES.CARGA.PROCESANDO', {
              archivo: ultimaCarga.nombre_archivo,
            })
          }}
        </template>
        <template
          v-else-if="
            ultimaCarga.estado === 'completado' &&
            ultimaCarga.tipo === 'devoluciones'
          "
        >
          {{
            t('HELIC3_INDICADORES.CARGA.RESULTADO_DEVOLUCIONES', {
              nuevas: ultimaCarga.filas_insertadas.toLocaleString(),
              omitidas: ultimaCarga.filas_omitidas.toLocaleString(),
              anio: ultimaCarga.anio,
            })
          }}
          <span
            v-if="ultimaCarga.tiendas_sin_casar?.length"
            class="block mt-1 text-n-amber-11"
          >
            {{
              t('HELIC3_INDICADORES.CARGA.TIENDAS_SIN_CASAR', {
                tiendas: listar(ultimaCarga.tiendas_sin_casar),
              })
            }}
          </span>
        </template>
        <template v-else-if="ultimaCarga.estado === 'completado'">
          {{
            t('HELIC3_INDICADORES.CARGA.RESULTADO', {
              nuevas: ultimaCarga.filas_insertadas.toLocaleString(),
              actualizadas: ultimaCarga.filas_actualizadas.toLocaleString(),
              duplicadas: ultimaCarga.filas_duplicadas.toLocaleString(),
            })
          }}
          <template v-if="ultimaCarga.errores?.length">
            {{
              t(
                'HELIC3_INDICADORES.CARGA.RESULTADO_ERRORES',
                { cantidad: ultimaCarga.errores.length.toLocaleString() },
                ultimaCarga.errores.length
              )
            }}
          </template>
        </template>
        <template v-else>
          {{
            t('HELIC3_INDICADORES.CARGA.RESULTADO_FALLIDO', {
              archivo: ultimaCarga.nombre_archivo,
            })
          }}
        </template>
      </p>

      <Dialog
        ref="dialogoConfirmar"
        type="edit"
        :title="tituloConfirmar"
        :description="
          t('HELIC3_INDICADORES.CARGA.CONFIRMAR_DESCRIPCION', {
            archivo: archivo?.name,
            modo: etiquetaModo,
          })
        "
        :confirm-button-label="t('HELIC3_INDICADORES.CARGA.PROCESAR')"
        @confirm="procesar"
      />
    </div>

    <!-- Historial -->
    <div
      class="rounded-xl outline outline-1 outline-n-weak bg-n-solid-1 overflow-hidden"
    >
      <p class="p-4 font-semibold border-b border-n-weak text-n-slate-12">
        {{ t('HELIC3_INDICADORES.CARGA.HISTORY') }}
      </p>

      <div v-if="cargando" class="flex justify-center py-8">
        <Spinner :size="24" />
      </div>

      <p
        v-else-if="!cargas.length"
        class="py-8 text-sm text-center text-n-slate-11"
      >
        {{ t('HELIC3_INDICADORES.CARGA.EMPTY') }}
      </p>

      <table v-else class="w-full text-sm">
        <thead class="text-xs text-n-slate-11">
          <tr>
            <th class="px-4 py-2 text-left font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_FILE') }}
            </th>
            <th class="px-4 py-2 text-left font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_MODE') }}
            </th>
            <th class="px-4 py-2 text-left font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_STATUS') }}
            </th>
            <th class="px-4 py-2 text-right font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_READ') }}
            </th>
            <th class="px-4 py-2 text-right font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_INSERTED') }}
            </th>
            <th class="px-4 py-2 text-right font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_UPDATED') }}
            </th>
            <th class="px-4 py-2 text-right font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_SKIPPED') }}
            </th>
            <th class="px-4 py-2 text-right font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_ERRORS') }}
            </th>
            <th class="px-4 py-2 text-right font-medium">
              {{ t('HELIC3_INDICADORES.CARGA.COL_ACTIONS') }}
            </th>
          </tr>
        </thead>
        <tbody>
          <template v-for="carga in cargas" :key="carga.id">
            <tr class="border-t border-n-weak">
              <td class="px-4 py-2 text-n-slate-11">
                {{ carga.nombre_archivo }}
                <span class="block text-xs text-n-slate-10">
                  {{
                    t(
                      `HELIC3_INDICADORES.CARGA.TIPO_${carga.tipo.toUpperCase()}`
                    )
                  }}{{ carga.anio ? ` · ${carga.anio}` : '' }}
                </span>
                <span
                  v-if="carga.tiendas_sin_casar?.length"
                  class="block text-xs text-n-amber-11"
                  :title="listar(carga.tiendas_sin_casar)"
                >
                  {{
                    t(
                      'HELIC3_INDICADORES.CARGA.TIENDAS_SIN_CASAR_CONTEO',
                      { cantidad: carga.tiendas_sin_casar.length },
                      carga.tiendas_sin_casar.length
                    )
                  }}
                </span>
              </td>
              <td class="px-4 py-2 text-n-slate-11">
                {{
                  t(`HELIC3_INDICADORES.CARGA.MODE_${carga.modo.toUpperCase()}`)
                }}
              </td>
              <td class="px-4 py-2 text-n-slate-11">
                {{
                  t(
                    `HELIC3_INDICADORES.CARGA.STATUS_${carga.estado.toUpperCase()}`
                  )
                }}
              </td>
              <td class="px-4 py-2 text-right tabular-nums text-n-slate-11">
                {{ carga.filas_leidas }}
              </td>
              <td class="px-4 py-2 text-right tabular-nums text-n-teal-11">
                {{ carga.filas_insertadas }}
              </td>
              <td class="px-4 py-2 text-right tabular-nums text-n-slate-11">
                {{ carga.filas_actualizadas }}
              </td>
              <td class="px-4 py-2 text-right tabular-nums text-n-amber-11">
                {{ carga.filas_omitidas }}
              </td>
              <td class="px-4 py-2 text-right">
                <button
                  v-if="carga.errores?.length"
                  type="button"
                  class="text-xs underline text-n-ruby-11"
                  @click="alternarErrores(carga.id)"
                >
                  {{
                    t('HELIC3_INDICADORES.CARGA.VIEW_ERRORS', {
                      cantidad: carga.errores.length,
                    })
                  }}
                </button>
                <span v-else class="text-xs text-n-slate-10">—</span>
              </td>
              <td class="px-4 py-2 text-right">
                <ConfirmButton
                  :label="t('HELIC3_INDICADORES.CARGA.DELETE')"
                  :confirm-label="t('HELIC3_INDICADORES.CARGA.DELETE_CONFIRM')"
                  variant="ghost"
                  color="slate"
                  confirm-color="ruby"
                  size="xs"
                  :is-loading="borrando.has(carga.id)"
                  @click="borrarCarga(carga)"
                />
              </td>
            </tr>
            <tr
              v-if="expandidas.has(carga.id) && carga.errores?.length"
              class="border-t border-n-weak bg-n-alpha-1"
            >
              <td colspan="9" class="px-4 py-3">
                <ul class="space-y-1 text-xs text-n-slate-11">
                  <li v-for="(error, index) in carga.errores" :key="index">
                    <span v-if="error.fila" class="font-medium text-n-slate-12">
                      {{
                        t('HELIC3_INDICADORES.CARGA.ERROR_ROW', {
                          fila: error.fila,
                        })
                      }}:
                    </span>
                    <span v-else class="font-medium text-n-slate-12">
                      {{ t('HELIC3_INDICADORES.CARGA.ERROR_GENERAL') }}:
                    </span>
                    {{ error.error }}
                  </li>
                </ul>
              </td>
            </tr>
          </template>
        </tbody>
      </table>
    </div>
  </div>
</template>
