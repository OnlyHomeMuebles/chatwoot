<script setup>
import { ref, computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Editor from 'dashboard/components-next/Editor/Editor.vue';
import PlantillaCorreoCard from './PlantillaCorreoCard.vue';
import {
  valorDe,
  atributosDe,
  gruposDisparador as armarGrupos,
} from './disparadores';

// misma regla basica que URI::MailTo::EMAIL_REGEXP en el servidor (que es el
// que valida de verdad); aqui solo evita mandar algo que claramente no es correo.
const CORREO_VALIDO = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

// COR-04/07: panel de la pestana Correos. Es el CONTENEDOR: habla con el store,
// arma los disparadores disponibles (procesos de garantia del catalogo y el
// cierre del caso) y la vista previa. Las tarjetas solo emiten eventos.
const { t } = useI18n();
const store = useStore();
const plantillas = useMapGetter('helic3Correos/getPlantillas');
const marcadores = useMapGetter('helic3Formatos/getMarcadores');
const catalogo = useMapGetter('pqrCatalogos/getCatalogo');
const currentRole = useMapGetter('getCurrentRole');
const currentUser = useMapGetter('getCurrentUser');
const esAdmin = computed(() => currentRole.value === 'administrator');

const previa = ref(null);

onMounted(() => {
  store.dispatch('helic3Correos/fetchPlantillas');
  store.dispatch('helic3Formatos/fetchMarcadores');
  store.dispatch('pqrCatalogos/fetchCatalogo', 'procesos_garantia');
});

// corre `accion`; si falla, muestra un aviso y lo traga. COR-06: el 422 trae
// el motivo exacto (marcador desconocido, bandeja no conectada): se muestra tal cual.
const conAviso = async accion => {
  try {
    return await accion();
  } catch (error) {
    const { status, data } = error?.response ?? {};
    if ([401, 403].includes(status)) {
      useAlert(t('TICKETS.CORREOS.FORBIDDEN'));
    } else {
      useAlert(data?.error || t('TICKETS.CORREOS.ERROR'));
    }
    return undefined;
  }
};

const guardar = ({ id, data }) =>
  conAviso(async () => {
    await store.dispatch('helic3Correos/actualizarPlantilla', { id, data });
    useAlert(t('TICKETS.CORREOS.GUARDADO'));
  });

const alternarActivo = plantilla =>
  conAviso(() =>
    store.dispatch('helic3Correos/actualizarPlantilla', {
      id: plantilla.id,
      data: { activo: !plantilla.activo },
    })
  );

// la vista previa muestra el borrador de la tarjeta (aunque no se haya
// guardado) dentro del mismo marco del correo real.
const dialogoPrevia = ref(null);
const previsualizar = ({ id, asunto, cuerpo }) =>
  conAviso(async () => {
    previa.value = await store.dispatch('helic3Correos/vistaPrevia', {
      id,
      asunto,
      cuerpo,
    });
    dialogoPrevia.value?.open?.();
  });

// COR-06: la prueba sale por la bandeja conectada al correo que se elija
// (por defecto, el del usuario), para verla tal cual llega en esa bandeja.
// El ultimo destino elegido se recuerda mientras la pestana siga abierta.
const dialogoPrueba = ref(null);
const pruebaPlantillaId = ref(null);
const pruebaDestinatario = ref('');
const destinatarioValido = computed(() =>
  CORREO_VALIDO.test(pruebaDestinatario.value.trim())
);

const abrirPrueba = id => {
  pruebaPlantillaId.value = id;
  if (!pruebaDestinatario.value) {
    pruebaDestinatario.value = currentUser.value?.email || '';
  }
  dialogoPrueba.value?.open?.();
};

const enviarPrueba = () =>
  conAviso(async () => {
    const destinatario = pruebaDestinatario.value.trim();
    await store.dispatch('helic3Correos/enviarPrueba', {
      id: pruebaPlantillaId.value,
      destinatario,
    });
    useAlert(t('TICKETS.CORREOS.PRUEBA_ENVIADA', { destinatario }));
    dialogoPrueba.value?.close?.();
  });

const eliminar = plantilla =>
  conAviso(async () => {
    await store.dispatch('helic3Correos/eliminarPlantilla', plantilla.id);
    useAlert(t('TICKETS.CORREOS.ELIMINADA'));
  });

// COR-07: disparadores del catalogo (procesos activos) y los que ya usa alguna plantilla.
const procesos = computed(() =>
  (catalogo.value('procesos_garantia') || []).filter(p => p.activo)
);
const usados = computed(() => new Set(plantillas.value.map(valorDe)));

const gruposPara = actual =>
  armarGrupos({
    t,
    procesos: procesos.value,
    usados: usados.value,
    actual,
  });

// COR-07: alta de un correo para cualquier disparador libre (un proceso de
// garantia o el cierre del caso).
const dialogoNuevo = ref(null);
const nuevoDisparador = ref('');
const nuevoAsunto = ref('');
const nuevoCuerpo = ref('');
const gruposNuevo = computed(() => gruposPara(null));
const hayLibres = computed(() =>
  gruposNuevo.value.some(g => g.options.some(o => !o.disabled))
);

const abrirNuevo = () => {
  nuevoDisparador.value = '';
  nuevoAsunto.value = '';
  nuevoCuerpo.value = '';
  dialogoNuevo.value?.open?.();
};

const crearPlantilla = () =>
  conAviso(async () => {
    await store.dispatch('helic3Correos/crearPlantilla', {
      ...atributosDe(nuevoDisparador.value),
      asunto: nuevoAsunto.value,
      cuerpo: nuevoCuerpo.value,
    });
    useAlert(t('TICKETS.CORREOS.CREADA'));
    dialogoNuevo.value?.close?.();
  });

const comoMarcador = nombre => `{{${nombre}}}`;
const copiar = async nombre => {
  await navigator.clipboard.writeText(comoMarcador(nombre));
  useAlert(t('TICKETS.FORMATOS.MARCADORES.COPIADO'));
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <div v-if="esAdmin" class="flex justify-end">
      <Button
        sm
        icon="i-lucide-plus"
        data-testid="btn-nuevo-correo"
        :disabled="!hayLibres"
        :label="t('TICKETS.CORREOS.NUEVO_CORREO')"
        @click="abrirNuevo"
      />
    </div>

    <div class="flex flex-col gap-2">
      <PlantillaCorreoCard
        v-for="plantilla in plantillas"
        :key="plantilla.id"
        :plantilla="plantilla"
        :es-admin="esAdmin"
        :grupos-disparador="gruposPara(valorDe(plantilla))"
        @guardar="guardar"
        @alternar-activo="alternarActivo"
        @previsualizar="previsualizar"
        @prueba="abrirPrueba"
        @eliminar="eliminar"
      />
    </div>

    <Dialog
      ref="dialogoPrevia"
      :title="previa?.asunto || t('TICKETS.CORREOS.VISTA_PREVIA')"
      :show-confirm-button="false"
      :cancel-button-label="t('TICKETS.CORREOS.CERRAR')"
      width="3xl"
    >
      <iframe
        v-if="previa"
        :srcdoc="previa.cuerpo_html"
        data-testid="iframe-previa"
        class="w-full h-[70vh] border rounded border-n-weak"
      />
    </Dialog>

    <details class="p-3 border border-n-weak rounded-lg">
      <summary class="font-medium cursor-pointer text-n-slate-12">
        {{ t('TICKETS.FORMATOS.MARCADORES.TITLE') }}
      </summary>
      <ul class="flex flex-col gap-1 mt-2">
        <li
          v-for="(meta, nombre) in marcadores"
          :key="nombre"
          class="flex items-center gap-2 text-sm"
        >
          <code class="text-n-slate-12">{{ comoMarcador(nombre) }}</code>
          <span class="text-n-slate-11">{{ meta.descripcion }}</span>
          <button
            :data-testid="`copiar-${nombre}`"
            class="text-n-blue-11"
            @click="copiar(nombre)"
          >
            {{ t('TICKETS.FORMATOS.MARCADORES.COPIAR') }}
          </button>
        </li>
      </ul>
    </details>

    <Dialog
      ref="dialogoPrueba"
      :title="t('TICKETS.CORREOS.PRUEBA_TITULO')"
      :description="t('TICKETS.CORREOS.PRUEBA_DESCRIPCION')"
      :confirm-button-label="t('TICKETS.CORREOS.PRUEBA_ENVIAR')"
      :disable-confirm-button="!destinatarioValido"
      @confirm="enviarPrueba"
    >
      <label class="flex flex-col gap-1 text-sm">
        <span class="font-medium text-n-slate-12">
          {{ t('TICKETS.CORREOS.PRUEBA_DESTINATARIO') }}
        </span>
        <input
          v-model="pruebaDestinatario"
          type="email"
          data-testid="input-prueba-destinatario"
          class="p-2 border rounded border-n-weak bg-n-alpha-black1"
          @keydown.enter.prevent="destinatarioValido && enviarPrueba()"
        />
      </label>
    </Dialog>

    <Dialog
      ref="dialogoNuevo"
      :title="t('TICKETS.CORREOS.NUEVO_CORREO')"
      :confirm-button-label="t('TICKETS.CORREOS.CREAR')"
      :disable-confirm-button="
        !nuevoDisparador || !nuevoAsunto.trim() || !nuevoCuerpo.trim()
      "
      width="2xl"
      @confirm="crearPlantilla"
    >
      <div class="flex flex-col gap-3">
        <div class="flex flex-col gap-1 text-sm">
          <span class="font-medium text-n-slate-12">
            {{ t('TICKETS.CORREOS.DISPARADOR') }}
          </span>
          <Select
            v-model="nuevoDisparador"
            data-testid="select-nuevo-disparador"
            :groups="gruposNuevo"
            :placeholder="t('TICKETS.CORREOS.ELEGIR_DISPARADOR')"
            :aria-label="t('TICKETS.CORREOS.DISPARADOR')"
          />
        </div>
        <label class="flex flex-col gap-1 text-sm">
          <span class="font-medium text-n-slate-12">
            {{ t('TICKETS.CORREOS.ASUNTO') }}
          </span>
          <input
            v-model="nuevoAsunto"
            data-testid="input-nuevo-asunto"
            class="p-2 border rounded border-n-weak bg-n-alpha-black1"
          />
        </label>
        <Editor
          v-model="nuevoCuerpo"
          data-testid="editor-nuevo-cuerpo"
          editor-key="plantilla-correo-nueva"
          :label="t('TICKETS.CORREOS.CUERPO')"
          channel-type="Context::Default"
          :focus-on-mount="false"
          :enable-canned-responses="false"
          :show-character-count="false"
          :max-length="0"
        />
      </div>
    </Dialog>
  </div>
</template>
