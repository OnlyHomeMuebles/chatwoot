<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TicketsAPI from 'dashboard/api/tickets';
import FormatosPanel from '../components/helic3/formatos/FormatosPanel.vue';
import CorreosPanel from '../components/helic3/correos/CorreosPanel.vue';

// Catalogos y parametros editables (ADM-01). Karen edita el vocabulario, las
// marcas de comportamiento y los tiempos del modulo sin consola. Lectura para
// agentes; solo administradores editan (el backend rechaza con 401).
const store = useStore();
const { t } = useI18n();

const TIPOS = [
  'categorias',
  'tipos',
  'motivos_pqr',
  'resultados',
  'etapas_pqr',
  'detalles_tipificados',
  'motivos_garantia',
  'procesos_garantia',
  'motivos_devolucion',
  'coberturas_ciudad',
];
const PARAMETROS = 'parametros';
const FORMATOS = 'formatos';
const CORREOS = 'correos';

// Campos propios de cada catalogo, con el CONTROL resuelto por el tipo de columna
// (no por el nombre): abre_garantia es enum en motivos y booleano en resultados.
// `default` solo se declara cuando el default en blanco (false) no coincide con
// el default real de la columna: genera_radicado nace en true (ADM-02).
const ENUM_ABRE_GARANTIA = ['nunca', 'siempre', 'segun_analisis'];
const CAMPOS = {
  categorias: [{ key: 'genera_radicado', tipo: 'bool', default: true }],
  tipos: [
    { key: 'plazo_dias_habiles', tipo: 'numero' },
    { key: 'derecho_peticion', tipo: 'bool' },
  ],
  motivos_pqr: [
    { key: 'categoria_id', tipo: 'categoria', requerido: true },
    { key: 'abre_garantia', tipo: 'enum', opciones: ENUM_ABRE_GARANTIA },
    { key: 'plazo_dias_habiles', tipo: 'numero' },
  ],
  resultados: [
    { key: 'cierra_pqr', tipo: 'bool' },
    { key: 'abre_garantia', tipo: 'bool' },
    { key: 'aprobacion_humana', tipo: 'bool' },
    { key: 'requiere_admin', tipo: 'bool' },
  ],
  etapas_pqr: [
    { key: 'detiene_reloj', tipo: 'bool' },
    { key: 'visible_cliente', tipo: 'bool' },
  ],
  detalles_tipificados: [],
  motivos_garantia: [
    { key: 'regla', tipo: 'texto' },
    { key: 'parametro_dias', tipo: 'numero' },
  ],
  procesos_garantia: [
    { key: 'es_terminal', tipo: 'bool' },
    { key: 'plazo_dias_habiles', tipo: 'numero' },
  ],
  motivos_devolucion: [],
  coberturas_ciudad: [
    { key: 'municipio_id', tipo: 'municipio' },
    { key: 'tecnico_propio', tipo: 'bool' },
    { key: 'origen_ruta', tipo: 'texto' },
  ],
};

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
    icono: 'i-lucide-refresh-cw',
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
const nuevo = reactive({});

const uiFlags = useMapGetter('pqrCatalogos/getUIFlags');
const getCatalogo = useMapGetter('pqrCatalogos/getCatalogo');
const parametros = useMapGetter('pqrCatalogos/getParametros');
const formatos = useMapGetter('helic3Formatos/getFormatos');
const plantillasCorreo = useMapGetter('helic3Correos/getPlantillas');
const currentRole = useMapGetter('getCurrentRole');

const esAdmin = computed(() => currentRole.value === 'administrator');
const esParametros = computed(() => tabActivo.value === PARAMETROS);
const esFormatos = computed(() => tabActivo.value === FORMATOS);
const esCorreos = computed(() => tabActivo.value === CORREOS);
const registros = computed(() => getCatalogo.value(tabActivo.value));
const camposActivos = computed(() => CAMPOS[tabActivo.value] || []);

// Categorias para el selector de motivos: se leen del catalogo de categorias
// (ya precargado en onMounted), no de los motivos existentes. Reconstruirlas
// desde los motivos dejaba el selector vacio hasta que existiera el primer
// motivo — y no se podia crear ese primero sin elegir categoria.
const categoriaOptions = computed(() =>
  (getCatalogo.value('categorias') || [])
    .filter(c => c.activo)
    .map(c => ({ value: c.id, label: c.nombre }))
);

const enumOptions = campo =>
  campo.opciones.map(op => ({
    value: op,
    label: t(`TICKETS.ADMIN.ENUM.${op.toUpperCase()}`),
  }));

// CIU-05: catálogo DANE para elegir la ciudad de una cobertura (mismo selector que el
// wizard de PQR en CIU-04). Lista grande: el ComboBox busca por nombre y el departamento
// entre paréntesis desambigua los municipios que se llaman igual.
const municipios = ref([]);
const departamentos = ref([]);
const municipioOptions = computed(() => {
  const deptoPorId = Object.fromEntries(
    departamentos.value.map(d => [d.id, d.nombre])
  );
  return municipios.value.map(m => ({
    value: m.id,
    label: deptoPorId[m.departamento_id]
      ? `${m.nombre} (${deptoPorId[m.departamento_id]})`
      : m.nombre,
  }));
});
const labelMunicipio = id =>
  municipioOptions.value.find(o => o.value === id)?.label || '';

// Modelo editable por fila (para comparar y guardar solo si cambio).
const ediciones = ref({});
const soloCampos = registro => {
  const modelo = { nombre: registro.nombre };
  camposActivos.value.forEach(c => {
    modelo[c.key] = registro[c.key];
  });
  return modelo;
};
watch(
  registros,
  nuevos => {
    const mapa = {};
    nuevos.forEach(r => {
      mapa[r.id] = soloCampos(r);
    });
    ediciones.value = mapa;
  },
  { immediate: true }
);

const reiniciarNuevo = () => {
  const base = { nombre: '', codigo: '' };
  camposActivos.value.forEach(c => {
    // el enum arranca en su primera opcion (no en '', que el select pinta como la
    // primera pero manda vacio y revienta la columna NOT NULL al crear)
    if (c.tipo === 'bool') base[c.key] = c.default ?? false;
    else if (c.tipo === 'enum') [base[c.key]] = c.opciones;
    else if (c.tipo === 'municipio') base[c.key] = null;
    else base[c.key] = '';
  });
  Object.keys(nuevo).forEach(k => delete nuevo[k]);
  Object.assign(nuevo, base);
};

const cargar = () => {
  // formatos y correos tienen su propio panel que carga sus datos al montarse.
  if (esFormatos.value || esCorreos.value) return;
  if (esParametros.value) {
    store.dispatch('pqrCatalogos/fetchParametros');
  } else {
    store.dispatch('pqrCatalogos/fetchCatalogo', tabActivo.value);
  }
};

onMounted(() => {
  reiniciarNuevo();
  cargar();
  // Precarga todos los catalogos: alimenta los conteos del menu lateral y el
  // selector de categorias de los motivos.
  Promise.all([
    ...TIPOS.map(tipo => store.dispatch('pqrCatalogos/fetchCatalogo', tipo)),
    store.dispatch('pqrCatalogos/fetchParametros'),
  ]).catch(() => useAlert(t('TICKETS.ADMIN.ERROR')));
  // COR-07: los conteos de Formatos y Correos tambien desde el inicio, sin
  // esperar a que se abra su panel. Correos es solo de administrador (un
  // agente recibiria 401); un fallo aqui no merece aviso: el panel lo muestra.
  store.dispatch('helic3Formatos/fetchFormatos').catch(() => {});
  if (esAdmin.value) {
    store.dispatch('helic3Correos/fetchPlantillas').catch(() => {});
  }
  // CIU-05: catálogo DANE para el selector de ciudad de las coberturas. Si falla, el
  // ComboBox queda vacío pero no rompe el resto del admin.
  TicketsAPI.municipios()
    .then(({ data }) => {
      departamentos.value = data.departamentos;
      municipios.value = data.municipios;
    })
    .catch(() => {});
});

// Conteo por catalogo para el badge del menu lateral.
const conteoDe = tipo => {
  if (tipo === PARAMETROS) return parametros.value.length;
  if (tipo === FORMATOS) return formatos.value.length;
  if (tipo === CORREOS) return plantillasCorreo.value.length;
  return (getCatalogo.value(tipo) || []).length;
};

const labelDe = tipo => t(`TICKETS.ADMIN.TABS.${tipo.toUpperCase()}`);
const descripcionDe = tipo => t(`TICKETS.ADMIN.DESC.${tipo.toUpperCase()}`);
const grupoTitulo = titulo => t(`TICKETS.ADMIN.GROUPS.${titulo}`);

watch(tabActivo, () => {
  reiniciarNuevo();
  cargar();
});

const conAviso = async accion => {
  try {
    await accion();
    useAlert(t('TICKETS.ADMIN.SAVED'));
  } catch (error) {
    // El back responde el detalle en dos formas segun el caso: las validaciones
    // del modelo (p.ej. un codigo mal formado, #127) viajan en data.message via
    // render_record_invalid; "esta referenciado"/"tipo desconocido" van en
    // data.error. Leemos ambos para que Karen vea POR QUE se rechazo, no un
    // "Error" pelado.
    useAlert(
      error?.response?.status === 401
        ? t('TICKETS.ADMIN.FORBIDDEN')
        : error?.response?.data?.message ||
            error?.response?.data?.error ||
            t('TICKETS.ADMIN.ERROR')
    );
  }
};

// Guarda solo los campos que cambiaron; si no cambio nada, no despacha.
const guardar = registro => {
  const modelo = ediciones.value[registro.id];
  const cambios = {};
  Object.entries(modelo).forEach(([clave, valor]) => {
    if (valor !== registro[clave]) cambios[clave] = valor;
  });
  if (Object.keys(cambios).length === 0) return;
  conAviso(() =>
    store.dispatch('pqrCatalogos/updateCatalogo', {
      tipo: tabActivo.value,
      id: registro.id,
      data: cambios,
    })
  );
};

const alternarActivo = registro =>
  conAviso(() =>
    store.dispatch('pqrCatalogos/updateCatalogo', {
      tipo: tabActivo.value,
      id: registro.id,
      data: { activo: !registro.activo },
    })
  );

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

const puedeCrear = computed(() => {
  if (!nuevo.nombre || !nuevo.codigo) return false;
  return camposActivos.value.every(c => !c.requerido || nuevo[c.key]);
});

const crear = () => {
  if (!puedeCrear.value) return;
  conAviso(async () => {
    await store.dispatch('pqrCatalogos/createCatalogo', {
      tipo: tabActivo.value,
      data: { ...nuevo },
    });
    reiniciarNuevo();
  });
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
        class="flex flex-col w-64 p-3 overflow-y-auto border-e border-n-weak shrink-0"
      >
        <section
          v-for="(grupo, indice) in GRUPOS"
          :key="grupo.titulo"
          class="flex flex-col gap-0.5 pb-3"
          :class="indice > 0 ? 'pt-3 border-t border-n-weak' : ''"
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
              class="flex items-center justify-between gap-2 py-1.5 text-sm ps-6 pe-2 border-s-2 border-solid rounded-e-lg"
              :class="
                tabActivo === tipo
                  ? 'border-n-blue-9 bg-n-blue-3 text-n-slate-12 font-medium'
                  : 'border-transparent text-n-slate-11 hover:bg-n-alpha-1'
              "
              :aria-current="tabActivo === tipo ? 'page' : undefined"
              @click="tabActivo = tipo"
            >
              <span class="truncate">{{ labelDe(tipo) }}</span>
              <span class="text-xs tabular-nums text-n-slate-10">
                {{ conteoDe(tipo) }}
              </span>
            </button>
          </template>
        </section>
      </aside>

      <div class="flex flex-col flex-1 min-w-0">
        <!-- Cabecera del panel: titulo, descripcion y contador -->
        <div
          class="flex items-center gap-3 px-6 py-3 border-b border-n-weak shrink-0"
        >
          <div class="flex flex-col gap-0.5 min-w-0">
            <h2 class="mb-0 text-base font-semibold text-n-slate-12">
              {{ labelDe(tabActivo) }}
            </h2>
            <p class="mb-0 text-sm text-n-slate-11">
              {{ descripcionDe(tabActivo) }}
            </p>
          </div>
          <div class="flex-1" />
          <span
            class="px-2 py-0.5 text-xs font-medium rounded-md bg-n-alpha-1 text-n-slate-11"
          >
            {{ conteoDe(tabActivo) }}
          </span>
        </div>

        <div class="flex-1 p-6 overflow-y-auto">
          <FormatosPanel v-if="esFormatos" />
          <CorreosPanel v-else-if="esCorreos" />

          <div
            v-else-if="uiFlags.isFetching"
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

          <!-- Catalogo -->
          <div v-else class="flex flex-col gap-3">
            <template v-for="registro in registros" :key="registro.id">
              <div
                v-if="ediciones[registro.id]"
                class="flex flex-wrap items-center gap-3 p-3 border rounded-lg border-n-weak"
                :class="registro.activo ? '' : 'opacity-50'"
              >
                <Input
                  v-model="ediciones[registro.id].nombre"
                  :disabled="!esAdmin"
                  class="min-w-40 flex-1"
                />
                <span class="text-xs tabular-nums text-n-slate-11">
                  {{ registro.codigo }}
                </span>
                <span
                  class="px-2 py-0.5 text-xs font-medium rounded-md"
                  :class="
                    registro.activo
                      ? 'bg-n-teal-3 text-n-teal-11'
                      : 'bg-n-slate-3 text-n-slate-11'
                  "
                >
                  {{
                    registro.activo
                      ? t('TICKETS.ADMIN.ACTIVE')
                      : t('TICKETS.ADMIN.INACTIVE')
                  }}
                </span>

                <!-- Marcas de comportamiento, control por tipo de columna -->
                <template v-for="campo in camposActivos" :key="campo.key">
                  <!-- genera_radicado no es un booleano cualquiera: apagarlo saca
                  la categoria del conteo frente a la SIC (ADM-02) -->
                  <template v-if="campo.key === 'genera_radicado'">
                    <label
                      class="flex items-center gap-1 text-xs cursor-pointer text-n-slate-11"
                    >
                      <input
                        v-model="ediciones[registro.id][campo.key]"
                        type="checkbox"
                        :disabled="!esAdmin"
                      />
                      {{ t('TICKETS.ADMIN.FLAGS.GENERA_RADICADO') }}
                    </label>
                    <span
                      v-if="!ediciones[registro.id][campo.key]"
                      class="px-2 py-0.5 text-xs rounded-md text-n-amber-11 bg-n-amber-3"
                    >
                      {{ t('TICKETS.ADMIN.GENERA_RADICADO_AVISO') }}
                    </span>
                  </template>
                  <label
                    v-else-if="campo.tipo === 'bool'"
                    class="flex items-center gap-1 text-xs cursor-pointer text-n-slate-11"
                    :title="t(`TICKETS.ADMIN.FLAGS.${campo.key.toUpperCase()}`)"
                  >
                    <input
                      v-model="ediciones[registro.id][campo.key]"
                      type="checkbox"
                      :disabled="!esAdmin"
                    />
                    {{ t(`TICKETS.ADMIN.FLAGS.${campo.key.toUpperCase()}`) }}
                  </label>
                  <Select
                    v-else-if="campo.tipo === 'enum'"
                    v-model="ediciones[registro.id][campo.key]"
                    :options="enumOptions(campo)"
                    :disabled="!esAdmin"
                    class="w-40"
                  />
                  <Select
                    v-else-if="campo.tipo === 'categoria'"
                    v-model="ediciones[registro.id][campo.key]"
                    :options="categoriaOptions"
                    :disabled="!esAdmin"
                    class="w-40"
                  />
                  <ComboBox
                    v-else-if="campo.tipo === 'municipio'"
                    v-model="ediciones[registro.id][campo.key]"
                    :options="municipioOptions"
                    :display-label="
                      labelMunicipio(ediciones[registro.id][campo.key])
                    "
                    :disabled="!esAdmin"
                    class="w-56"
                  />
                  <Input
                    v-else
                    v-model="ediciones[registro.id][campo.key]"
                    :type="campo.tipo === 'numero' ? 'number' : 'text'"
                    :disabled="!esAdmin"
                    :placeholder="
                      t(`TICKETS.ADMIN.FLAGS.${campo.key.toUpperCase()}`)
                    "
                    class="w-32"
                  />
                </template>

                <div v-if="esAdmin" class="flex items-center gap-2 ml-auto">
                  <Button
                    :label="t('TICKETS.ADMIN.SAVE')"
                    sm
                    @click="guardar(registro)"
                  />
                  <Button
                    :label="
                      registro.activo
                        ? t('TICKETS.ADMIN.DEACTIVATE')
                        : t('TICKETS.ADMIN.ACTIVATE')
                    "
                    faded
                    xs
                    @click="alternarActivo(registro)"
                  />
                  <Button
                    icon="i-lucide-trash-2"
                    data-testid="btn-borrar"
                    ghost
                    ruby
                    xs
                    @click="pedirBorrado(registro)"
                  />
                </div>
              </div>
            </template>

            <!-- Alta: nombre, codigo y los campos propios del catalogo -->
            <div
              v-if="esAdmin"
              class="flex flex-wrap items-center gap-3 pt-3 mt-2 border-t border-n-weak"
            >
              <Input
                v-model="nuevo.nombre"
                :placeholder="t('TICKETS.ADMIN.NEW_NAME')"
                class="min-w-40 flex-1"
              />
              <Input
                v-model="nuevo.codigo"
                :placeholder="t('TICKETS.ADMIN.NEW_CODE')"
                class="w-40"
              />
              <template
                v-for="campo in camposActivos"
                :key="`nuevo-${campo.key}`"
              >
                <template v-if="campo.key === 'genera_radicado'">
                  <label
                    class="flex items-center gap-1 text-xs cursor-pointer text-n-slate-11"
                  >
                    <input v-model="nuevo[campo.key]" type="checkbox" />
                    {{ t('TICKETS.ADMIN.FLAGS.GENERA_RADICADO') }}
                  </label>
                  <span
                    v-if="!nuevo[campo.key]"
                    class="px-2 py-0.5 text-xs rounded-md text-n-amber-11 bg-n-amber-3"
                  >
                    {{ t('TICKETS.ADMIN.GENERA_RADICADO_AVISO') }}
                  </span>
                </template>
                <label
                  v-else-if="campo.tipo === 'bool'"
                  class="flex items-center gap-1 text-xs cursor-pointer text-n-slate-11"
                >
                  <input v-model="nuevo[campo.key]" type="checkbox" />
                  {{ t(`TICKETS.ADMIN.FLAGS.${campo.key.toUpperCase()}`) }}
                </label>
                <Select
                  v-else-if="campo.tipo === 'enum'"
                  v-model="nuevo[campo.key]"
                  :options="enumOptions(campo)"
                  class="w-40"
                />
                <Select
                  v-else-if="campo.tipo === 'categoria'"
                  v-model="nuevo[campo.key]"
                  :options="categoriaOptions"
                  :placeholder="t('TICKETS.ADMIN.FLAGS.CATEGORIA_ID')"
                  class="w-40"
                />
                <ComboBox
                  v-else-if="campo.tipo === 'municipio'"
                  v-model="nuevo[campo.key]"
                  :options="municipioOptions"
                  :display-label="labelMunicipio(nuevo[campo.key])"
                  :placeholder="t('TICKETS.ADMIN.FLAGS.MUNICIPIO_ID')"
                  class="w-56"
                />
                <Input
                  v-else
                  v-model="nuevo[campo.key]"
                  :type="campo.tipo === 'numero' ? 'number' : 'text'"
                  :placeholder="
                    t(`TICKETS.ADMIN.FLAGS.${campo.key.toUpperCase()}`)
                  "
                  class="w-32"
                />
              </template>
              <Button
                :label="t('TICKETS.ADMIN.ADD')"
                icon="i-lucide-plus"
                sm
                :disabled="!puedeCrear"
                :is-loading="uiFlags.isSaving"
                @click="crear"
              />
            </div>
          </div>
        </div>
      </div>
    </div>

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
