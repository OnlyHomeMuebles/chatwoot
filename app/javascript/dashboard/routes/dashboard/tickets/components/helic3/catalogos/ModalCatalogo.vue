<script setup>
import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Interruptor from '../Interruptor.vue';
import { comoCodigo } from '../texto';
import { useMunicipios } from '../../../composables/helic3/useMunicipios';
import { CAMPOS, causaDelError } from './configuracion';

// Crear y editar un registro de catalogo (ADM-05). Si el servidor rechaza, el modal
// queda abierto con lo escrito y muestra la causa.
const props = defineProps({
  tipo: { type: String, required: true },
  categorias: { type: Array, default: () => [] },
  procesos: { type: Array, default: () => [] },
});

const store = useStore();
const { t } = useI18n();
const uiFlags = useMapGetter('pqrCatalogos/getUIFlags');

const CODIGO_VALIDO = /^[a-z0-9_]+$/;

const dialogo = ref(null);
const registro = ref(null); // null = crear
const modelo = reactive({});
const codigoAMano = ref(false);
const error = ref('');

const campos = computed(() => CAMPOS[props.tipo]);
const esEdicion = computed(() => !!registro.value);
const titulo = computed(() =>
  t(
    `TICKETS.ADMIN.RECORD.${props.tipo.toUpperCase()}.${esEdicion.value ? 'EDIT' : 'NEW'}`
  )
);
const etiquetaNombre = computed(() =>
  t(
    `TICKETS.ADMIN.FORM.${props.tipo === 'coberturas_ciudad' ? 'CITY' : 'NAME'}`
  )
);
const etiquetaCampo = campo =>
  `${t(`TICKETS.ADMIN.FLAGS.${campo.key.toUpperCase()}`)}${campo.requerido ? ' *' : ''}`;

const {
  cargar: cargarMunicipios,
  opciones: opcionesMunicipio,
  etiqueta: etiquetaMunicipio,
  buscar: buscarMunicipio,
} = useMunicipios();

const valorInicial = campo => {
  if (registro.value) return registro.value[campo.key] ?? '';
  if (campo.tipo === 'bool') return campo.default ?? false;
  // el enum arranca en su primera opcion: la columna es NOT NULL
  return campo.tipo === 'enum' ? campo.opciones[0] : '';
};

const abrir = (existente = null) => {
  registro.value = existente;
  error.value = '';
  codigoAMano.value = false;
  Object.keys(modelo).forEach(clave => delete modelo[clave]);
  modelo.nombre = existente?.nombre ?? '';
  modelo.codigo = existente?.codigo ?? '';
  campos.value.forEach(campo => {
    modelo[campo.key] = valorInicial(campo);
  });
  // Catalogo DANE (CIU-05): lista grande, solo se pide si hace falta.
  if (campos.value.some(c => c.tipo === 'municipio')) {
    buscarMunicipio('');
    if (!opcionesMunicipio.value.length) cargarMunicipios();
  }
  dialogo.value.open();
};

const cambiarNombre = nombre => {
  modelo.nombre = nombre;
  if (!esEdicion.value && !codigoAMano.value) {
    modelo.codigo = comoCodigo(nombre);
  }
};

// Al borrar el codigo se vuelve a proponer desde el nombre.
const cambiarCodigo = codigo => {
  modelo.codigo = codigo;
  codigoAMano.value = codigo !== '';
};

// Solo activas, mas la actual aunque este inactiva: si no, el selector saldria vacio.
const opcionesCategoria = computed(() =>
  props.categorias
    .filter(c => c.activo || c.id === registro.value?.categoria_id)
    .map(c => ({ value: c.id, label: c.nombre }))
);

// AbrirGarantia busca el proceso por su codigo. Uno guardado que ya no se ofrece se
// conserva y se muestra.
const opcionesProceso = computed(() => {
  const guardado = registro.value?.origen_ruta;
  const opciones = props.procesos
    .filter(p => p.activo || p.codigo === guardado)
    .map(p => ({ value: p.codigo, label: p.nombre }));
  if (guardado && !opciones.some(o => o.value === guardado)) {
    opciones.push({ value: guardado, label: guardado });
  }
  return [
    { value: '', label: t('TICKETS.ADMIN.FORM.NO_PROCESS') },
    ...opciones,
  ];
});

const opcionesDe = campo => {
  if (campo.tipo === 'categoria') return opcionesCategoria.value;
  if (campo.tipo === 'proceso') return opcionesProceso.value;
  return campo.opciones.map(op => ({
    value: op,
    label: t(`TICKETS.ADMIN.ENUM.${op.toUpperCase()}`),
  }));
};

const codigoInvalido = computed(
  () => !!modelo.codigo && !CODIGO_VALIDO.test(modelo.codigo)
);
const mensajeCodigo = computed(() =>
  t(`TICKETS.ADMIN.FORM.${esEdicion.value ? 'CODE_LOCKED' : 'CODE_HINT'}`)
);

const numeroInvalido = campo =>
  campo.tipo === 'numero' &&
  modelo[campo.key] !== '' &&
  !(Number.isInteger(modelo[campo.key]) && modelo[campo.key] > 0);

const puedeGuardar = computed(
  () =>
    !!modelo.nombre?.trim() &&
    !!modelo.codigo &&
    (esEdicion.value || !codigoInvalido.value) &&
    campos.value.every(c => !numeroInvalido(c)) &&
    campos.value.every(c => !c.requerido || modelo[c.key] !== '')
);

// Lo vacio viaja como null: las columnas opcionales quedan sin valor.
const datos = computed(() => ({
  nombre: modelo.nombre.trim(),
  ...Object.fromEntries(
    campos.value.map(({ key }) => [
      key,
      modelo[key] === '' ? null : modelo[key],
    ])
  ),
}));

const cambios = () =>
  Object.fromEntries(
    Object.entries(datos.value).filter(
      ([clave, valor]) => valor !== (registro.value[clave] ?? null)
    )
  );

const guardar = async () => {
  if (!puedeGuardar.value || uiFlags.value.isSaving) return;
  error.value = '';
  try {
    if (esEdicion.value) {
      const data = cambios();
      if (Object.keys(data).length) {
        await store.dispatch('pqrCatalogos/updateCatalogo', {
          tipo: props.tipo,
          id: registro.value.id,
          data,
        });
      }
    } else {
      await store.dispatch('pqrCatalogos/createCatalogo', {
        tipo: props.tipo,
        data: { ...datos.value, codigo: modelo.codigo },
      });
    }
    dialogo.value.close();
    useAlert(t('TICKETS.ADMIN.SAVED'));
  } catch (e) {
    error.value = causaDelError(e, t);
  }
};

defineExpose({ abrir });
</script>

<template>
  <Dialog
    ref="dialogo"
    :title="titulo"
    :description="t('TICKETS.ADMIN.FORM.REQUIRED_HINT')"
    @confirm="guardar"
  >
    <div class="flex flex-col gap-4">
      <Input
        :model-value="modelo.nombre"
        name="nombre"
        :label="etiquetaNombre"
        autofocus
        @update:model-value="cambiarNombre"
      />
      <Input
        :model-value="modelo.codigo"
        name="codigo"
        :label="t('TICKETS.ADMIN.FORM.CODE')"
        :disabled="esEdicion"
        :message="mensajeCodigo"
        :message-type="codigoInvalido && !esEdicion ? 'error' : 'info'"
        custom-input-class="font-mono"
        @update:model-value="cambiarCodigo"
      />
      <template v-for="campo in campos" :key="campo.key">
        <div
          v-if="campo.tipo === 'bool'"
          class="flex flex-col gap-2 pt-3 border-t border-n-weak"
        >
          <div class="flex items-center justify-between gap-4">
            <span class="text-sm text-n-slate-12">
              {{ etiquetaCampo(campo) }}
            </span>
            <Interruptor
              v-model="modelo[campo.key]"
              :label="etiquetaCampo(campo)"
            />
          </div>
          <p
            v-if="campo.key === 'genera_radicado' && !modelo[campo.key]"
            class="px-2 py-1 mb-0 text-xs rounded-md text-n-amber-11 bg-n-amber-3"
          >
            {{ t('TICKETS.ADMIN.GENERA_RADICADO_AVISO') }}
          </p>
        </div>
        <Input
          v-else-if="campo.tipo === 'numero' || campo.tipo === 'texto'"
          v-model="modelo[campo.key]"
          :name="campo.key"
          :type="campo.tipo === 'numero' ? 'number' : 'text'"
          :label="etiquetaCampo(campo)"
          :placeholder="t('TICKETS.ADMIN.FORM.OPTIONAL')"
          :message="
            numeroInvalido(campo) ? t('TICKETS.ADMIN.FORM.NUMBER_HINT') : ''
          "
          :message-type="numeroInvalido(campo) ? 'error' : 'info'"
        />
        <div v-else class="flex flex-col gap-1.5">
          <span class="text-heading-3 text-n-slate-12">
            {{ etiquetaCampo(campo) }}
          </span>
          <ComboBox
            v-if="campo.tipo === 'municipio'"
            v-model="modelo[campo.key]"
            use-api-results
            :options="opcionesMunicipio"
            :display-label="etiquetaMunicipio(modelo[campo.key])"
            @search="buscarMunicipio"
          />
          <Select
            v-else
            v-model="modelo[campo.key]"
            :options="opcionesDe(campo)"
            :placeholder="
              campo.tipo === 'categoria'
                ? t('TICKETS.ADMIN.FORM.SELECT_CATEGORY')
                : ''
            "
            :aria-label="etiquetaCampo(campo)"
            class="!w-full [&>select]:w-full"
          />
        </div>
      </template>
      <p
        v-if="error"
        role="alert"
        class="px-3 py-2 mb-0 text-sm rounded-lg text-n-ruby-11 bg-n-ruby-3"
      >
        {{ error }}
      </p>
    </div>
    <template #footer>
      <div class="flex justify-end gap-2 pt-4 border-t border-n-weak">
        <Button
          type="button"
          variant="outline"
          color="slate"
          :label="t('TICKETS.ADMIN.FORM.CANCEL')"
          @click="dialogo.close()"
        />
        <Button
          type="submit"
          :label="
            esEdicion
              ? t('TICKETS.ADMIN.FORM.SAVE_CHANGES')
              : t('TICKETS.ADMIN.FORM.CREATE')
          "
          :disabled="!puedeGuardar || uiFlags.isSaving"
          :is-loading="uiFlags.isSaving"
        />
      </div>
    </template>
  </Dialog>
</template>
