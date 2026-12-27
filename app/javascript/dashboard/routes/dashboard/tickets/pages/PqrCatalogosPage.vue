<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import FormatosPanel from '../components/helic3/formatos/FormatosPanel.vue';
import CorreosPanel from '../components/helic3/correos/CorreosPanel.vue';
import TablaCatalogo from '../components/helic3/catalogos/TablaCatalogo.vue';
import ModalCatalogo from '../components/helic3/catalogos/ModalCatalogo.vue';
import {
  TIPOS,
  causaDelError,
} from '../components/helic3/catalogos/configuracion';

// Catalogos y parametros editables (ADM-01). Karen edita el vocabulario, las
// marcas de comportamiento y los tiempos del modulo sin consola. Lectura para
// agentes; solo administradores editan (el backend rechaza con 401).
// ADM-05: cada catalogo es una tabla; crear y editar van en un modal.
const store = useStore();
const { t } = useI18n();

const PARAMETROS = 'parametros';
const FORMATOS = 'formatos';
const CORREOS = 'correos';

// ADM-03: menu lateral en cuatro grupos plegables (mockup 11-dic). Parametros,
// Formatos y Correos dejan de ir sueltos al final y pasan al grupo
// Configuracion general.
const GRUPOS = [
  {
    titulo: 'PQR',
    icono: 'i-lucide-folder',
    items: [
      'categorias',
      'tipos',
      'motivos_pqr',
      'resultados',
      'etapas_pqr',
      'detalles_tipificados',
    ],
  },
  {
    titulo: 'GARANTIA',
    icono: 'i-lucide-shield',
    items: ['motivos_garantia', 'procesos_garantia', 'coberturas_ciudad'],
  },
  {
    // IND-06: solo el motivo es propio de Devolucion; detalle tipificado y
    // proceso ya estan arriba (se reusan tal cual de Garantia).
    titulo: 'DEVOLUCION',
    icono: 'i-lucide-undo-2',
    items: ['motivos_devolucion'],
  },
  {
    titulo: 'CONFIGURACION',
    icono: 'i-lucide-settings',
    items: [PARAMETROS, FORMATOS, CORREOS],
  },
];

// ADM-03: grupos plegados por titulo. Todos abiertos al entrar; no se persiste.
const plegados = reactive({});
const alternarGrupo = titulo => {
  plegados[titulo] = !plegados[titulo];
};

const tabActivo = ref(TIPOS[0]);

const getCatalogo = useMapGetter('pqrCatalogos/getCatalogo');
const parametros = useMapGetter('pqrCatalogos/getParametros');
const formatos = useMapGetter('helic3Formatos/getFormatos');
const plantillasCorreo = useMapGetter('helic3Correos/getPlantillas');
const currentRole = useMapGetter('getCurrentRole');

const esAdmin = computed(() => currentRole.value === 'administrator');
const esCatalogo = computed(() => TIPOS.includes(tabActivo.value));
const esParametros = computed(() => tabActivo.value === PARAMETROS);
const esFormatos = computed(() => tabActivo.value === FORMATOS);
const esCorreos = computed(() => tabActivo.value === CORREOS);
const registros = computed(() => getCatalogo.value(tabActivo.value));
const categorias = computed(() => getCatalogo.value('categorias'));
const procesos = computed(() => getCatalogo.value('procesos_garantia'));

// El indicador de carga es solo para la primera vez: cada escritura recarga el
// catalogo y no puede hacer desaparecer la tabla.
const cargados = reactive({});
const pedir = async tipo => {
  try {
    if (tipo === PARAMETROS) {
      await store.dispatch('pqrCatalogos/fetchParametros');
    } else {
      await store.dispatch('pqrCatalogos/fetchCatalogo', tipo);
    }
  } finally {
    cargados[tipo] = true;
  }
};

const avisarFallo = () => useAlert(t('TICKETS.ADMIN.ERROR'));

onMounted(() => {
  // Carga todos los catalogos: alimenta los conteos, las categorias de los motivos
  // y los procesos de la cobertura.
  Promise.all([...TIPOS, PARAMETROS].map(pedir)).catch(avisarFallo);
  // COR-07: los conteos de Formatos y Correos tambien desde el inicio, sin
  // esperar a que se abra su panel. Correos es solo de administrador (un
  // agente recibiria 401); un fallo aqui no merece aviso: el panel lo muestra.
  store.dispatch('helic3Formatos/fetchFormatos').catch(() => {});
  if (esAdmin.value) {
    store.dispatch('helic3Correos/fetchPlantillas').catch(() => {});
  }
});

// Conteo del titulo del panel.
const conteoDe = tipo => {
  if (tipo === PARAMETROS) return parametros.value.length;
  if (tipo === FORMATOS) return formatos.value.length;
  if (tipo === CORREOS) return plantillasCorreo.value.length;
  return (getCatalogo.value(tipo) || []).length;
};

const labelDe = tipo => t(`TICKETS.ADMIN.TABS.${tipo.toUpperCase()}`);
const descripcionDe = tipo => t(`TICKETS.ADMIN.DESC.${tipo.toUpperCase()}`);
const grupoTitulo = titulo => t(`TICKETS.ADMIN.GROUPS.${titulo}`);

const opcionesSeccion = computed(() =>
  GRUPOS.map(grupo => ({
    label: grupoTitulo(grupo.titulo),
    options: grupo.items.map(tipo => ({ value: tipo, label: labelDe(tipo) })),
  }))
);

// formatos y correos tienen su propio panel que carga sus datos al montarse.
watch(tabActivo, tipo => {
  if (tipo !== FORMATOS && tipo !== CORREOS) pedir(tipo).catch(avisarFallo);
});

const conAviso = async accion => {
  try {
    await accion();
    useAlert(t('TICKETS.ADMIN.SAVED'));
  } catch (error) {
    useAlert(causaDelError(error, t));
  }
};

const actualizar = (registro, data) =>
  conAviso(() =>
    store.dispatch('pqrCatalogos/updateCatalogo', {
      tipo: tabActivo.value,
      id: registro.id,
      data,
    })
  );

const alternarActivo = registro =>
  actualizar(registro, { activo: !registro.activo });

const alternarSic = registro =>
  actualizar(registro, { genera_radicado: !registro.genera_radicado });

const modalCatalogo = ref(null);

// Borrar pide confirmacion: un clic en la basura no debe borrar de una (coherente
// con la doctrina de desactivar-no-borrar del propio controlador).
const dialogoBorrar = ref(null);
const registroABorrar = ref(null);

const pedirBorrado = registro => {
  registroABorrar.value = registro;
  dialogoBorrar.value.open();
};

const eliminar = () => {
  const registro = registroABorrar.value;
  dialogoBorrar.value.close();
  if (!registro) return;
  conAviso(() =>
    store.dispatch('pqrCatalogos/deleteCatalogo', {
      tipo: tabActivo.value,
      id: registro.id,
    })
  );
};

// Aviso ANTES de guardar un parametro obligatorio vacio (no solo el error del back).
// Devuelve true si el editor se puede cerrar (guardo o no habia cambios); false si
// el valor quedo vacio (se mantiene abierto para corregir).
const guardarParametro = (parametro, valor) => {
  if (valor === '' || valor === null) {
    useAlert(t('TICKETS.ADMIN.PARAM_REQUIRED', { param: parametro.etiqueta }));
    return false;
  }
  if (valor === parametro.valor) return true;
  conAviso(() =>
    store.dispatch('pqrCatalogos/updateParametro', {
      id: parametro.id,
      data: { valor },
    })
  );
  return true;
};

// Editor de parametros en modal (PRM): algunos valores son mensajes largos del
// agente, asi que se editan en un area de texto grande en lugar del input en linea.
const editorParamRef = ref(null);
const parametroEnEdicion = ref(null);
const valorEnEdicion = ref('');

const abrirEditorParametro = parametro => {
  if (!esAdmin.value) return;
  parametroEnEdicion.value = parametro;
  valorEnEdicion.value = parametro.valor ?? '';
  editorParamRef.value?.open();
};

const confirmarEditorParametro = () => {
  if (guardarParametro(parametroEnEdicion.value, valorEnEdicion.value)) {
    editorParamRef.value?.close();
  }
};
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-background">
    <header
      class="flex flex-wrap items-center gap-3 px-6 py-4 border-b border-n-weak bg-n-slate-3 shrink-0"
    >
      <div class="flex flex-col gap-1 min-w-0">
        <h1 class="mb-0 font-serif text-2xl font-medium text-n-slate-12">
          {{ t('TICKETS.ADMIN.TITLE') }}
        </h1>
        <p class="mb-0 text-sm text-n-slate-11">
          {{ t('TICKETS.ADMIN.SUBTITLE') }}
        </p>
      </div>
      <div class="flex-1" />
      <span
        v-if="!esAdmin"
        class="px-2 py-1 text-sm rounded-md text-n-amber-11 bg-n-amber-3"
      >
        {{ t('TICKETS.ADMIN.READ_ONLY') }}
      </span>
    </header>

    <!-- Dos paneles: menu lateral agrupado + contenido del catalogo -->
    <div class="flex flex-1 min-h-0">
      <aside
        class="hidden p-3 overflow-y-auto lg:flex flex-col w-60 border-e border-n-weak shrink-0"
      >
        <section
          v-for="grupo in GRUPOS"
          :key="grupo.titulo"
          class="flex flex-col gap-0.5 pb-4"
        >
          <button
            type="button"
            class="flex items-center gap-2 px-2 py-1.5 rounded-lg hover:bg-n-alpha-1"
            :aria-expanded="!plegados[grupo.titulo]"
            @click="alternarGrupo(grupo.titulo)"
          >
            <span
              :class="grupo.icono"
              class="size-4 shrink-0 text-n-slate-11"
            />
            <span
              class="flex-1 text-sm font-semibold truncate text-start text-n-slate-12"
            >
              {{ grupoTitulo(grupo.titulo) }}
            </span>
            <span
              class="transition-transform i-lucide-chevron-down size-4 shrink-0 text-n-slate-10"
              :class="plegados[grupo.titulo] ? '-rotate-90' : ''"
            />
          </button>
          <template v-if="!plegados[grupo.titulo]">
            <button
              v-for="tipo in grupo.items"
              :key="tipo"
              type="button"
              class="flex items-center py-2 text-sm rounded-lg ps-8 pe-2"
              :class="
                tabActivo === tipo
                  ? 'bg-n-blue-3 text-n-blue-11 font-semibold'
                  : 'text-n-slate-11 hover:bg-n-alpha-1'
              "
              :aria-current="tabActivo === tipo ? 'page' : undefined"
              @click="tabActivo = tipo"
            >
              <span class="truncate">{{ labelDe(tipo) }}</span>
            </button>
          </template>
        </section>
      </aside>

      <div class="flex flex-col flex-1 min-w-0">
        <!-- Por debajo de 1024 px el menu lateral pasa a ser este selector -->
        <div class="px-4 pt-4 lg:hidden">
          <Select
            v-model="tabActivo"
            :groups="opcionesSeccion"
            :aria-label="t('TICKETS.ADMIN.SECTION')"
            class="!w-full [&>select]:w-full"
          />
        </div>
        <!-- Cabecera del panel: titulo con su conteo y descripcion -->
        <div
          class="flex flex-col gap-0.5 px-5 py-3 border-b border-n-weak shrink-0"
        >
          <h2 class="mb-0 text-base font-semibold text-n-slate-12">
            {{ `${labelDe(tabActivo)} · ${conteoDe(tabActivo)}` }}
          </h2>
          <p class="mb-0 text-sm text-n-slate-11">
            {{ descripcionDe(tabActivo) }}
          </p>
        </div>

        <div class="flex-1 p-4 overflow-y-auto">
          <FormatosPanel v-if="esFormatos" />
          <CorreosPanel v-else-if="esCorreos" />

          <div
            v-else-if="!cargados[tabActivo]"
            class="flex items-center justify-center py-12 text-n-slate-11"
          >
            <Spinner :size="24" />
          </div>

          <!-- Parametros: cada fila abre un editor en modal con area de texto grande
               (PRM), util para los mensajes largos del agente. -->
          <div v-else-if="esParametros" class="flex flex-col max-w-2xl gap-2">
            <button
              v-for="parametro in parametros"
              :key="parametro.id"
              type="button"
              :disabled="!esAdmin"
              class="flex items-center gap-3 p-3 text-left transition-colors border rounded-lg border-n-weak hover:bg-n-alpha-1 disabled:cursor-default disabled:opacity-70"
              @click="abrirEditorParametro(parametro)"
            >
              <div class="flex-1 min-w-0">
                <p class="mb-0 text-sm font-medium text-n-slate-12">
                  {{ parametro.etiqueta }}
                </p>
                <p class="mb-0 text-xs truncate text-n-slate-11">
                  {{ parametro.valor }}
                </p>
              </div>
              <span class="text-xs shrink-0 text-n-slate-10">
                {{ parametro.unidad }}
              </span>
            </button>
          </div>

          <TablaCatalogo
            v-else
            :key="tabActivo"
            :tipo="tabActivo"
            :registros="registros"
            :categorias="categorias"
            :procesos="procesos"
            :editable="esAdmin"
            @crear="modalCatalogo.abrir()"
            @editar="modalCatalogo.abrir($event)"
            @borrar="pedirBorrado"
            @alternar-activo="alternarActivo"
            @alternar-sic="alternarSic"
          />
        </div>
      </div>
    </div>

    <ModalCatalogo
      v-if="esCatalogo"
      ref="modalCatalogo"
      :tipo="tabActivo"
      :categorias="categorias"
      :procesos="procesos"
    />

    <Dialog
      ref="dialogoBorrar"
      type="alert"
      :title="t('TICKETS.ADMIN.DELETE_TITLE')"
      :description="t('TICKETS.ADMIN.DELETE_DESCRIPTION')"
      :confirm-button-label="t('TICKETS.ADMIN.DELETE_CONFIRM')"
      @confirm="eliminar"
    />

    <!-- Editor de parametros (PRM): area de texto grande para el valor, util para
         los mensajes largos del agente. El titulo es la etiqueta del parametro. -->
    <Dialog
      ref="editorParamRef"
      type="edit"
      :title="parametroEnEdicion?.etiqueta"
      :description="parametroEnEdicion?.unidad"
      :confirm-button-label="t('TICKETS.ADMIN.SAVE')"
      width="2xl"
      @confirm="confirmarEditorParametro"
    >
      <textarea
        v-model="valorEnEdicion"
        rows="8"
        class="w-full p-3 text-sm border rounded-lg resize-y border-n-weak bg-n-alpha-1 text-n-slate-12 focus:outline-none focus:border-n-brand"
      />
    </Dialog>
  </div>
</template>
