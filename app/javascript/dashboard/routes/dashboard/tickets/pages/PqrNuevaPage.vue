<script setup>
// MAN-02: pagina "Nueva PQR manual". Wizard de 2 pasos (Datos del caso +
// Cliente y compra) que radica a mano, sin conversacion, guardando la ficha
// (MAN-01) en un solo POST y luego subiendo los adjuntos. La garantia NO es un
// paso de la creacion: nace al resolver (MAN-03). Estructura tomada del mockup
// v12; estilo con components-next + tokens n-* (como el resto de PQR).
import { computed, reactive, ref, onMounted, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter, useRoute } from 'vue-router';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import TicketsAPI from 'dashboard/api/tickets';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
// ERP-11: consulta del cliente por cedula contra el ERP (ERP-08) para autocompletar.
import { useErpCliente } from '../composables/helic3/useErpCliente';
import { useMunicipios } from '../composables/helic3/useMunicipios';
// ERP-15: selector de facturas + productos del cliente contra el ERP.
import { useErpFacturas } from '../composables/helic3/useErpFacturas';
import ErpBadge from '../components/helic3/ErpBadge.vue';
import ErpSinDato from '../components/helic3/ErpSinDato.vue';

const store = useStore();
const router = useRouter();
const route = useRoute();
const { t } = useI18n();

const catalogos = useMapGetter('tickets/getCatalogos');
const agents = useMapGetter('agents/getAgents');
const currentUserId = useMapGetter('getCurrentUserID');

const TOTAL_PASOS = 2;
const paso = ref(1);
const errorBackend = ref(''); // mensaje 422 del backend
const errorPaso = ref(''); // validacion del paso actual
const guardando = ref(false);
const adjuntos = ref([]); // [{ id, file }] en memoria hasta crear (id -> :key estable)
let adjuntoSeq = 0; // ids locales incrementales: el nombre+tamano NO es unico (un
// mismo archivo se puede elegir dos veces) y colisionaria como :key
const hoyISO = new Date().toISOString().slice(0, 10); // tope del selector de fecha

const form = reactive({
  tipo_id: null,
  motivo_pqr_id: null,
  description: '',
  assignee_id: null,
  etapa_id: null,
  cedula: '',
  cliente_nombre: '',
  cliente_telefono: '',
  cliente_email: '',
  numero_orden: '',
  factura_fecha: '',
  producto_nombre: '',
  producto_referencia: '',
  municipio_id: null,
  direccion: '',
  centro_operacion_nombre: '',
});

// Cambio A: el wizard puede abrirse desde una conversacion (boton del chat); el
// display_id llega por query. Entonces la PQR se asocia a esa conversacion y, con
// conversacion, el cliente deja de ser obligatorio (el backend lo toma del contacto).
const conversationDisplayId = route.query.conversation || null;
const vieneDeConversacion = computed(() => !!conversationDisplayId);

// ERP-11: el boton "Consultar Siesa" aparece solo si el ERP esta encendido (ERP-04).
const erp = useErpCliente(form);
const erpHabilitado = computed(() => Boolean(catalogos.value.erp_habilitado));

// ERP-15: una sola peticion trae el cliente (ERP-11) y sus facturas; se reparte la lista
// al selector. Si la consulta se cancela (null), no se toca el selector: lo maneja la nueva.
const facturasErp = useErpFacturas(form);
const consultarSiesa = async ({ refrescar = false } = {}) => {
  const facturas = await erp.consultar({ refrescar });
  if (facturas !== null) facturasErp.recibir(facturas);
};
// ERP-14: "Volver a consultar" salta el cache de 24h; sirve cuando la factura entro a Siesa
// despues de la primera consulta. Visible solo cuando ya hubo un resultado.
const reconsultarSiesa = () => consultarSiesa({ refrescar: true });
const hayConsultaErp = computed(
  () => !['idle', 'consultando'].includes(erp.estado.value)
);
// ERP-15 (m1): total de la factura y valor de cada producto en pesos.
const moneda = valor =>
  valor == null
    ? ''
    : `$${Number(valor).toLocaleString('es-CO', { maximumFractionDigits: 0 })}`;
// Cambiar la cedula limpia ambos (no mezclar cliente ni facturas de dos personas).
const alCambiarCedula = () => {
  erp.alCambiarCedula();
  facturasErp.limpiar();
};

// Aviso segun el resultado de la consulta; ningun estado bloquea "Crear PQR".
const AVISOS_ERP = {
  encontrado: 'TICKETS.NUEVA.CLIENTE.ERP_ENCONTRADO',
  no_encontrado: 'TICKETS.NUEVA.CLIENTE.ERP_NO_ENCONTRADO',
  no_disponible: 'TICKETS.NUEVA.CLIENTE.ERP_NO_DISPONIBLE',
  cedula_invalida: 'TICKETS.NUEVA.CLIENTE.ERP_CEDULA_INVALIDA',
};
const avisoErp = computed(() =>
  AVISOS_ERP[erp.estado.value] ? t(AVISOS_ERP[erp.estado.value]) : ''
);
const avisoErpClase = computed(() =>
  erp.estado.value === 'encontrado' ? 'text-n-teal-11' : 'text-n-amber-11'
);

const opciones = (lista, label = 'nombre') =>
  (lista || []).map(x => ({ value: x.id, label: x[label] }));

// CIU-04: catálogo DANE para el selector de ciudad. Se carga aparte de los catálogos de
// clasificación (es una lista grande); el ComboBox busca por nombre y el departamento entre
// paréntesis desambigua los municipios que se llaman igual (p. ej. La Unión).
// La carga, las opciones y la búsqueda normalizada viven en el composable compartido
// con el expediente (useMunicipios), para no duplicar.
const {
  cargar: cargarMunicipios,
  opciones: municipioOptions,
  etiqueta: etiquetaMunicipio,
  buscar: buscarMunicipio,
} = useMunicipios();
const municipioLabel = computed(() => etiquetaMunicipio(form.municipio_id));

const tipoOptions = computed(() => opciones(catalogos.value.tipos));
const motivoOptions = computed(() => opciones(catalogos.value.motivos_pqr));
const responsableOptions = computed(() =>
  (agents.value || []).map(a => ({ value: a.id, label: a.name }))
);

// Etapa al radicar: solo las operativas (no detienen el reloj). Solucionado no se
// ofrece aqui, es un acto de resolucion (RES-01). El backend aplica la misma regla.
const etapaOptions = computed(() =>
  (catalogos.value.etapas_pqr || [])
    .filter(e => !e.detiene_reloj)
    .map(e => ({ value: e.id, label: e.nombre }))
);

const etapaSeleccionada = computed(() =>
  (catalogos.value.etapas_pqr || []).find(etapa => etapa.id === form.etapa_id)
);

const descripcionEtapa = computed(() => {
  switch (etapaSeleccionada.value?.codigo) {
    case 'nuevo':
      return t('TICKETS.NUEVA.CASO.ETAPA_DESCRIPCION.NUEVO');
    case 'en_gestion':
      return t('TICKETS.NUEVA.CASO.ETAPA_DESCRIPCION.EN_GESTION');
    case 'solucionado':
      return t('TICKETS.NUEVA.CASO.ETAPA_DESCRIPCION.SOLUCIONADO');
    default:
      return t('TICKETS.NUEVA.CASO.ETAPA_DESCRIPCION.DEFAULT');
  }
});

// Arranca en la primera etapa operativa que NO es la inicial ("En gestion"): al radicar
// a mano el agente ya la va a trabajar (revision Jhan). Se identifica por los flags
// (inicial / detiene_reloj), no por el texto del codigo, para que Karen pueda renombrar
// las etapas sin romper esto. Si no hubiera una no-inicial, cae en la inicial.
watch(
  () => catalogos.value.etapas_pqr,
  etapas => {
    if (form.etapa_id) return;
    const operativas = (etapas || []).filter(e => !e.detiene_reloj);
    const defecto =
      operativas.find(e => !e.inicial) || operativas.find(e => e.inicial);
    if (defecto) form.etapa_id = defecto.id;
  },
  { immediate: true }
);

const buscarNombre = (lista, id) =>
  (lista || []).find(x => x.id === id)?.nombre || null;

const tipoNombre = computed(() =>
  buscarNombre(catalogos.value.tipos, form.tipo_id)
);
const motivoNombre = computed(() =>
  buscarNombre(catalogos.value.motivos_pqr, form.motivo_pqr_id)
);
const categoriaDerivada = computed(() => {
  const motivo = (catalogos.value.motivos_pqr || []).find(
    x => x.id === form.motivo_pqr_id
  );
  return motivo?.categoria?.nombre || null;
});
const responsableNombre = computed(
  () => (agents.value || []).find(a => a.id === form.assignee_id)?.name || null
);

onMounted(() => {
  // El responsable arranca en el usuario actual (quien crea la PQR); el campo
  // sigue editable para reasignarlo a otro agente.
  form.assignee_id = currentUserId.value;
  store
    .dispatch('tickets/getCatalogos')
    .catch(() => useAlert(t('TICKETS.CREATE.CATALOGS_ERROR')));
  store.dispatch('agents/get');
  // CIU-04: catálogo de municipios para el selector de ciudad (composable compartido).
  // Si falla, el selector queda vacío pero no bloquea crear la PQR (ciudad opcional).
  cargarMunicipios();
});

const onAdjuntos = event => {
  adjuntos.value.push(
    ...Array.from(event.target.files).map(file => {
      adjuntoSeq += 1;
      return { id: adjuntoSeq, file };
    })
  );
  event.target.value = '';
};
const quitarAdjunto = id => {
  adjuntos.value = adjuntos.value.filter(a => a.id !== id);
};

// "Volver" va siempre a la bandeja de PQR (destino determinista; no depende del
// historial del navegador, que con una URL directa o un refresh podria no existir).
const volverABandeja = () =>
  router.push({
    name: 'tickets_index',
    params: { accountId: route.params.accountId },
  });

const editarEtapas = () =>
  router.push({
    name: 'helic3_catalogos_admin',
    params: { accountId: route.params.accountId },
  });

// Paso 1: motivo y descripcion obligatorios (CA2). Paso 2: cliente y telefono
// (coherente con la validacion de borde de MAN-01 para una PQR sin conversacion).
const validarPaso1 = () => {
  if (!form.motivo_pqr_id) return t('TICKETS.NUEVA.ERRORES.MOTIVO');
  if (!form.description.trim()) return t('TICKETS.NUEVA.ERRORES.DESCRIPCION');
  return '';
};
const validarPaso2 = () => {
  // Con conversacion asociada, el cliente sale del contacto del chat: no se exige
  // reescribirlo (coherente con validar_radicacion_manual! del backend).
  if (vieneDeConversacion.value) return '';
  if (!form.cliente_nombre.trim()) return t('TICKETS.NUEVA.ERRORES.CLIENTE');
  if (!form.cliente_telefono.trim()) return t('TICKETS.NUEVA.ERRORES.TELEFONO');
  return '';
};

const continuar = () => {
  const falla = validarPaso1();
  if (falla) {
    errorPaso.value = falla;
    return;
  }
  errorPaso.value = '';
  paso.value = 2;
};
const anterior = () => {
  errorPaso.value = '';
  paso.value = 1;
};

// Salto por el stepper: solo hacia atras (no se salta adelante sin validar), y
// limpia el error del paso para no arrastrar un mensaje del paso que se deja.
const irAPaso = n => {
  if (n >= paso.value) return;
  errorPaso.value = '';
  paso.value = n;
};

const subirUno = async (ticketId, archivo) => {
  try {
    const formData = new FormData();
    formData.append('archivo', archivo);
    await TicketsAPI.subirDocumento(ticketId, formData);
  } catch (e) {
    useAlert(t('TICKETS.NUEVA.ADJUNTO_FALLO', { nombre: archivo.name }));
  }
};

// uno por uno (secuencial, encadenando promesas: sin for-of ni await-en-bucle). Si
// uno falla, se avisa y se sigue; la PQR ya existe y se navega igual al detalle.
const subirAdjuntos = ticketId =>
  adjuntos.value.reduce(
    (cadena, { file }) => cadena.then(() => subirUno(ticketId, file)),
    Promise.resolve()
  );

const crear = async () => {
  if (guardando.value) return; // evita doble envio (doble clic -> dos radicaciones)
  const fallaPaso1 = validarPaso1();
  if (fallaPaso1) {
    paso.value = 1;
    errorPaso.value = fallaPaso1;
    return;
  }
  const fallaPaso2 = validarPaso2();
  if (fallaPaso2) {
    errorPaso.value = fallaPaso2;
    return;
  }
  errorPaso.value = '';
  errorBackend.value = '';
  guardando.value = true;
  try {
    const title = [motivoNombre.value, form.cliente_nombre]
      .filter(Boolean)
      .join(' · ');
    const payload = {
      ticket: {
        title,
        description: form.description,
        tipo_id: form.tipo_id,
        motivo_pqr_id: form.motivo_pqr_id,
        assignee_id: form.assignee_id,
        etapa_id: form.etapa_id,
        numero_orden: form.numero_orden || null,
        // display_id de la conversacion si vino del chat (null = PQR manual suelta);
        // el backend lo traduce a id de BD y asocia la PQR.
        conversation_id: conversationDisplayId,
        // ERP-08/11: el backend reconsulta y marca procedencia (erp vs humano) solo si la
        // ultima consulta exitosa fue con la cedula que esta en el campo.
        consultado_erp: erp.consultadoErp(),
        datos: {
          cedula: form.cedula,
          cliente_nombre: form.cliente_nombre,
          cliente_telefono: form.cliente_telefono,
          cliente_email: form.cliente_email,
          municipio_id: form.municipio_id,
          direccion: form.direccion,
          centro_operacion_nombre: form.centro_operacion_nombre,
          producto_nombre: form.producto_nombre,
          producto_referencia: form.producto_referencia,
          factura_fecha: form.factura_fecha || null,
          // ERP-15 (B3): los productos elegidos en el selector (uno o varios de una factura);
          // el backend los cruza contra el cache y marca cuales son de Siesa.
          productos: facturasErp.productosElegidos(),
        },
      },
    };
    // Pasa por el store (no TicketsAPI directo) para que ADD_TICKET registre la PQR
    // y se maneje isCreating; el store devuelve el ticket creado.
    const ticket = await store.dispatch('tickets/create', payload);
    await subirAdjuntos(ticket.id);
    useAlert(t('TICKETS.NUEVA.CREADA', { consecutivo: ticket.display_id }));
    router.push({
      name: 'helic3_pqr_detail',
      params: { accountId: route.params.accountId, id: ticket.id },
    });
  } catch (e) {
    // El backend usa dos claves: las validaciones de Rails viajan en data.message,
    // pero errores de negocio como la etapa inicial faltante (CAS-01) van en
    // data.error. Se leen ambos para no caer al generico (mismo criterio que el
    // admin de catalogos).
    errorBackend.value =
      e?.response?.data?.message ||
      e?.response?.data?.error ||
      t('TICKETS.NUEVA.ERRORES.GENERAL');
  } finally {
    guardando.value = false;
  }
};

const pasos = computed(() => [
  { n: 1, label: t('TICKETS.NUEVA.PASO1') },
  { n: 2, label: t('TICKETS.NUEVA.PASO2') },
]);

// Superficie para las pruebas (Vitest) del wizard: estado y acciones del flujo.
defineExpose({
  form,
  paso,
  adjuntos,
  errorPaso,
  errorBackend,
  continuar,
  crear,
  volverABandeja,
  erp,
  erpHabilitado,
  avisoErp,
  facturasErp,
  consultarSiesa,
  reconsultarSiesa,
  hayConsultaErp,
});
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-background">
    <!-- Encabezado -->
    <header
      class="flex flex-wrap items-center gap-3 px-6 py-4 border-b border-n-weak shrink-0"
    >
      <div class="flex items-center gap-2">
        <h1 class="mb-0 text-xl font-semibold tracking-tight text-n-slate-12">
          {{ t('TICKETS.NUEVA.TITLE') }}
        </h1>
        <span
          class="px-2 py-0.5 text-xs font-medium rounded-md bg-n-alpha-1 text-n-slate-11"
        >
          {{ t('TICKETS.NUEVA.BADGE') }}
        </span>
      </div>
      <div class="flex-1" />
      <Button
        faded
        color="slate"
        size="sm"
        :label="t('TICKETS.NUEVA.VOLVER')"
        @click="volverABandeja"
      />
    </header>

    <!-- Cuerpo -->
    <div class="flex-1 p-6 overflow-y-auto">
      <div
        class="grid max-w-[85rem] mx-auto gap-6 items-start xl:grid-cols-[minmax(0,1fr)_18rem]"
      >
        <!-- Columna principal -->
        <div class="min-w-0">
          <p class="mb-5 text-sm text-n-slate-11">
            {{ t('TICKETS.NUEVA.SUBTITLE') }}
          </p>

          <!-- Navegacion de pasos -->
          <nav
            class="grid grid-cols-2 gap-2 mb-5"
            :aria-label="t('TICKETS.NUEVA.PASOS_ARIA')"
          >
            <button
              v-for="p in pasos"
              :key="p.n"
              type="button"
              class="flex items-center gap-2.5 px-3 py-3 text-start border rounded-lg"
              :class="
                paso === p.n
                  ? 'border-n-blue-9 bg-n-blue-3 text-n-blue-11'
                  : p.n < paso
                    ? 'border-n-weak text-n-slate-11 hover:bg-n-alpha-1 cursor-pointer'
                    : 'border-n-weak text-n-slate-10 cursor-default'
              "
              @click="irAPaso(p.n)"
            >
              <span
                class="flex items-center justify-center w-6 h-6 text-xs rounded-full shrink-0"
                :class="
                  paso === p.n
                    ? 'bg-n-blue-9 text-white'
                    : 'bg-n-alpha-2 text-n-slate-11'
                "
              >
                {{ p.n }}
              </span>
              <span class="text-xs font-medium">{{ p.label }}</span>
            </button>
          </nav>

          <!-- PASO 1: Datos del caso -->
          <section
            v-show="paso === 1"
            class="overflow-hidden border rounded-lg border-n-weak bg-n-solid-1"
          >
            <div class="px-5 py-4 border-b border-n-weak">
              <h2 class="mb-0 text-sm font-semibold text-n-slate-12">
                {{ t('TICKETS.NUEVA.CASO.TITLE') }}
              </h2>
              <p class="mt-1 mb-0 text-xs text-n-slate-11">
                {{ t('TICKETS.NUEVA.CASO.SUBTITLE') }}
              </p>
            </div>
            <div class="flex flex-col gap-5 px-5 py-5">
              <div class="grid gap-5 sm:grid-cols-2">
                <div class="flex flex-col gap-1">
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t('TICKETS.NUEVA.CASO.TIPO') }}
                  </span>
                  <Select
                    v-model="form.tipo_id"
                    :options="tipoOptions"
                    :placeholder="t('TICKETS.NUEVA.CASO.TIPO_PH')"
                    class="w-full [&_select]:w-full"
                  />
                </div>
                <div class="flex flex-col gap-1">
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t('TICKETS.NUEVA.CASO.ETAPA') }}
                  </span>
                  <Select
                    v-model="form.etapa_id"
                    :options="etapaOptions"
                    :placeholder="t('TICKETS.NUEVA.CASO.ETAPA_PH')"
                    class="w-full [&_select]:w-full"
                  />
                </div>
              </div>
              <div
                v-if="etapaSeleccionada"
                class="flex flex-wrap items-center justify-between gap-3 px-4 py-3 text-sm rounded-lg bg-n-teal-3 text-n-teal-11"
              >
                <span>
                  {{
                    t('TICKETS.NUEVA.CASO.ETAPA_RESUMEN', {
                      etapa: etapaSeleccionada.nombre,
                      descripcion: descripcionEtapa,
                    })
                  }}
                </span>
                <Button
                  link
                  color="teal"
                  size="sm"
                  :label="t('TICKETS.NUEVA.CASO.EDITAR_ETAPAS')"
                  @click="editarEtapas"
                />
              </div>
              <div class="grid items-start gap-5 sm:grid-cols-2">
                <div class="flex flex-col gap-1">
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t('TICKETS.NUEVA.CASO.MOTIVO') }}
                    <span class="text-n-blue-11">*</span>
                  </span>
                  <Select
                    v-model="form.motivo_pqr_id"
                    :options="motivoOptions"
                    :placeholder="t('TICKETS.NUEVA.CASO.MOTIVO_PH')"
                    class="w-full [&_select]:w-full"
                  />
                  <span
                    v-if="categoriaDerivada"
                    class="text-xs text-n-slate-11"
                  >
                    {{
                      t('TICKETS.CREATE.FORM_CATEGORY_DERIVED', {
                        category: categoriaDerivada,
                      })
                    }}
                  </span>
                </div>
                <div class="flex flex-col gap-1">
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t('TICKETS.NUEVA.CASO.RESPONSABLE') }}
                  </span>
                  <Select
                    v-model="form.assignee_id"
                    :options="responsableOptions"
                    :placeholder="t('TICKETS.NUEVA.CASO.RESPONSABLE_PH')"
                    class="w-full [&_select]:w-full"
                  />
                </div>
              </div>
              <div class="flex flex-col gap-2">
                <span class="text-sm font-medium text-n-slate-12">
                  {{ t('TICKETS.NUEVA.CASO.ADJUNTOS') }}
                </span>
                <label
                  class="flex flex-col items-center px-4 py-5 text-center border border-dashed rounded-lg cursor-pointer border-n-weak hover:border-n-blue-9"
                >
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t('TICKETS.NUEVA.CASO.ADJUNTOS_CTA') }}
                  </span>
                  <span class="mt-1 text-xs text-n-slate-11">
                    {{ t('TICKETS.NUEVA.CASO.ADJUNTOS_HINT') }}
                  </span>
                  <input
                    type="file"
                    multiple
                    class="sr-only"
                    accept="image/*,.pdf,.doc,.docx"
                    @change="onAdjuntos"
                  />
                </label>
                <div
                  v-for="a in adjuntos"
                  :key="a.id"
                  class="flex items-center gap-3 px-3 py-2 text-xs rounded-lg bg-n-alpha-1"
                >
                  <span class="flex-1 min-w-0 break-words">{{
                    a.file.name
                  }}</span>
                  <button
                    type="button"
                    class="flex text-n-slate-11 hover:text-n-ruby-11"
                    :aria-label="t('TICKETS.NUEVA.CASO.ADJUNTO_QUITAR')"
                    @click="quitarAdjunto(a.id)"
                  >
                    <Icon icon="i-lucide-x" class="w-3.5 h-3.5" />
                  </button>
                </div>
              </div>
              <TextArea
                v-model="form.description"
                :label="t('TICKETS.NUEVA.CASO.DESCRIPCION')"
                :placeholder="t('TICKETS.NUEVA.CASO.DESCRIPCION_PH')"
                :max-length="2000"
                auto-height
              />
            </div>
          </section>

          <!-- PASO 2: Cliente y compra -->
          <div v-show="paso === 2" class="flex flex-col gap-5">
            <!-- CIU-04: sin overflow-hidden aqui; el campo Ciudad es el ultimo de la
                 tarjeta y su desplegable (ComboBox, absolute) se sale del borde; con
                 overflow-hidden la tarjeta lo recortaba y la lista no se veia. -->
            <section class="border rounded-lg border-n-weak bg-n-solid-1">
              <div class="px-5 py-4 border-b border-n-weak">
                <h2 class="mb-0 text-sm font-semibold text-n-slate-12">
                  {{ t('TICKETS.NUEVA.CLIENTE.TITLE') }}
                </h2>
                <p class="mt-1 mb-0 text-xs text-n-slate-11">
                  {{ t('TICKETS.NUEVA.CLIENTE.SUBTITLE') }}
                </p>
              </div>
              <div class="flex flex-col gap-5 px-5 py-5">
                <!-- Cedula + boton "Consultar Siesa" (solo si el ERP esta encendido). -->
                <div class="flex flex-col gap-1">
                  <span class="mb-0.5 text-heading-3 text-n-slate-12">
                    {{ t('TICKETS.NUEVA.CLIENTE.CEDULA') }}
                  </span>
                  <div class="flex items-start gap-2">
                    <Input
                      v-model="form.cedula"
                      class="flex-1"
                      :placeholder="t('TICKETS.NUEVA.CLIENTE.CEDULA_PH')"
                      @update:model-value="alCambiarCedula()"
                      @keyup.enter="consultarSiesa()"
                    />
                    <Button
                      v-if="erpHabilitado && !hayConsultaErp"
                      type="button"
                      :label="t('TICKETS.NUEVA.CLIENTE.CONSULTAR_SIESA')"
                      icon="i-lucide-search"
                      :is-loading="erp.isPending.value"
                      :disabled="!form.cedula"
                      faded
                      @click="consultarSiesa()"
                    />
                    <Button
                      v-if="erpHabilitado && hayConsultaErp"
                      type="button"
                      :label="t('TICKETS.NUEVA.CLIENTE.RECONSULTAR')"
                      icon="i-lucide-refresh-cw"
                      :is-loading="erp.isPending.value"
                      :disabled="!form.cedula"
                      faded
                      @click="reconsultarSiesa()"
                    />
                  </div>
                  <span v-if="avisoErp" class="text-xs" :class="avisoErpClase">
                    {{ avisoErp }}
                  </span>
                </div>
                <div class="grid gap-5 sm:grid-cols-2">
                  <div class="flex flex-col gap-1">
                    <Input
                      v-model="form.cliente_nombre"
                      :label="`${t('TICKETS.NUEVA.CLIENTE.NOMBRE')} *`"
                      :placeholder="t('TICKETS.NUEVA.CLIENTE.NOMBRE_PH')"
                      @update:model-value="erp.alEditar('cliente_nombre')"
                    />
                    <ErpBadge v-if="erp.tieneBadge('cliente_nombre')" />
                  </div>
                  <div class="flex flex-col gap-1">
                    <Input
                      v-model="form.cliente_telefono"
                      type="tel"
                      :label="`${t('TICKETS.NUEVA.CLIENTE.TELEFONO')} *`"
                      :placeholder="t('TICKETS.NUEVA.CLIENTE.TELEFONO_PH')"
                      @update:model-value="erp.alEditar('cliente_telefono')"
                    />
                    <ErpBadge v-if="erp.tieneBadge('cliente_telefono')" />
                    <ErpSinDato v-if="erp.sinDato('cliente_telefono')" />
                  </div>
                </div>
                <div class="flex flex-col gap-1">
                  <Input
                    v-model="form.cliente_email"
                    type="email"
                    :label="t('TICKETS.NUEVA.CLIENTE.CORREO')"
                    :placeholder="t('TICKETS.NUEVA.CLIENTE.CORREO_PH')"
                    @update:model-value="erp.alEditar('cliente_email')"
                  />
                  <ErpBadge v-if="erp.tieneBadge('cliente_email')" />
                  <ErpSinDato v-if="erp.sinDato('cliente_email')" />
                </div>
                <!-- ERP-18a: Dirección y Ciudad viven en Datos del cliente, de ancho
                     completo (como Correo) y en ese orden, según el mockup. -->
                <div class="flex flex-col gap-1">
                  <!-- Dirección como textarea (auto-height, sin max-length) para que
                       las direcciones largas se vean completas y no "se corten". -->
                  <TextArea
                    v-model="form.direccion"
                    :label="t('TICKETS.NUEVA.DIRECCION.DIRECCION')"
                    :placeholder="t('TICKETS.NUEVA.DIRECCION.DIRECCION_PH')"
                    auto-height
                    @update:model-value="erp.alEditar('direccion')"
                  />
                  <ErpBadge v-if="erp.tieneBadge('direccion')" />
                  <ErpSinDato v-if="erp.sinDato('direccion')" />
                </div>
                <div class="flex flex-col gap-1">
                  <span class="text-sm font-medium text-n-slate-12">
                    {{ t('TICKETS.NUEVA.DIRECCION.CIUDAD') }}
                  </span>
                  <!-- CIU-04: la ciudad se elige del catálogo DANE (no texto libre). El
                       ComboBox busca por nombre y muestra "Municipio (Departamento)" para
                       desambiguar los que se llaman igual; se guarda municipio_id. -->
                  <ComboBox
                    v-model="form.municipio_id"
                    :options="municipioOptions"
                    :display-label="municipioLabel"
                    :placeholder="t('TICKETS.NUEVA.DIRECCION.CIUDAD_PH')"
                    use-api-results
                    class="w-full [&>div]:w-full [&>div>button]:w-full"
                    @open="buscarMunicipio('')"
                    @search="buscarMunicipio"
                    @update:model-value="erp.alEditar('municipio_id')"
                  />
                  <ErpBadge v-if="erp.tieneBadge('municipio_id')" />
                  <ErpSinDato v-if="erp.sinDato('municipio_id')" />
                </div>
              </div>
            </section>

            <!-- ERP-15: facturas + productos de Siesa. Al elegir se llenan los campos de
                 "Compra" de abajo; si no esta en la lista, se escriben a mano. Aparece
                 solo cuando la consulta trajo facturas. -->
            <section
              v-if="facturasErp.facturas.value.length"
              class="overflow-hidden border rounded-lg border-n-weak bg-n-solid-1"
            >
              <div class="px-5 py-4 border-b border-n-weak">
                <h2 class="mb-0 text-sm font-semibold text-n-slate-12">
                  {{ t('TICKETS.NUEVA.COMPRA.SELECTOR_TITLE') }}
                </h2>
                <p class="mt-1 mb-0 text-xs text-n-slate-11">
                  {{ t('TICKETS.NUEVA.COMPRA.SELECTOR_HINT') }}
                </p>
              </div>
              <div class="flex flex-col gap-4 px-5 py-5">
                <div
                  v-for="factura in facturasErp.facturas.value"
                  :key="factura.numero"
                  class="border rounded-lg border-n-weak"
                >
                  <div
                    class="flex flex-wrap items-center gap-2 px-4 py-2.5 border-b border-n-weak bg-n-alpha-1"
                  >
                    <span class="text-xs font-semibold text-n-slate-12">{{
                      factura.numero
                    }}</span>
                    <span class="text-xs text-n-slate-11">{{
                      factura.fecha
                    }}</span>
                    <span
                      v-if="factura.centro_operacion"
                      class="text-xs text-n-slate-11"
                    >
                      · {{ factura.centro_operacion
                      }}<template v-if="factura.centro_operacion_nombre">
                        – {{ factura.centro_operacion_nombre }}</template
                      >
                    </span>
                    <span
                      v-if="factura.total != null"
                      class="ml-auto text-xs font-semibold text-n-slate-12"
                    >
                      {{ moneda(factura.total) }}
                    </span>
                  </div>
                  <div
                    v-for="(item, idx) in factura.items"
                    :key="`${factura.numero}-${item.referencia}-${idx}`"
                    class="flex items-center gap-3 px-4 py-2.5"
                  >
                    <div class="flex-1 min-w-0">
                      <p class="mb-0 text-sm break-words text-n-slate-12">
                        {{ item.descripcion }}
                      </p>
                      <p class="mb-0 text-xs text-n-slate-11">
                        {{ item.referencia }} ·
                        {{
                          t('TICKETS.NUEVA.COMPRA.SELECTOR_CANT', {
                            n: item.cantidad,
                          })
                        }}
                        <template v-if="item.valor != null">
                          · {{ moneda(item.valor) }}
                        </template>
                      </p>
                    </div>
                    <Button
                      type="button"
                      size="sm"
                      faded
                      :label="
                        facturasErp.estaElegido(factura, idx)
                          ? t('TICKETS.NUEVA.COMPRA.SELECTOR_ELEGIDO')
                          : t('TICKETS.NUEVA.COMPRA.SELECTOR_ELEGIR')
                      "
                      :class="
                        facturasErp.estaElegido(factura, idx)
                          ? '!bg-n-blue-3 !text-n-blue-11'
                          : ''
                      "
                      @click="facturasErp.alternar(factura, idx)"
                    />
                  </div>
                </div>
              </div>
            </section>

            <section
              class="overflow-hidden border rounded-lg border-n-weak bg-n-solid-1"
            >
              <div class="px-5 py-4 border-b border-n-weak">
                <h2 class="mb-0 text-sm font-semibold text-n-slate-12">
                  {{ t('TICKETS.NUEVA.COMPRA.TITLE') }}
                </h2>
              </div>
              <div class="flex flex-col gap-5 px-5 py-5">
                <div class="grid gap-5 sm:grid-cols-2">
                  <Input
                    v-model="form.numero_orden"
                    :label="t('TICKETS.NUEVA.COMPRA.FACTURA')"
                    :placeholder="t('TICKETS.NUEVA.COMPRA.FACTURA_PH')"
                  />
                  <Input
                    v-model="form.factura_fecha"
                    type="date"
                    :max="hoyISO"
                    :label="t('TICKETS.NUEVA.COMPRA.FECHA')"
                  />
                </div>
                <!-- ERP-18a/b: centro de operación entre Factura/Fecha y Producto/Referencia
                     según el mockup. 18b lo autollena desde la factura elegida (badge Siesa). -->
                <div class="flex flex-col gap-1">
                  <Input
                    v-model="form.centro_operacion_nombre"
                    :label="t('TICKETS.NUEVA.COMPRA.CENTRO')"
                    :placeholder="t('TICKETS.NUEVA.COMPRA.CENTRO_PH')"
                    @update:model-value="facturasErp.alEditarCentro()"
                  />
                  <ErpBadge v-if="facturasErp.centroEsSiesa.value" />
                </div>
                <div class="grid gap-5 sm:grid-cols-2">
                  <Input
                    v-model="form.producto_nombre"
                    :label="t('TICKETS.NUEVA.COMPRA.PRODUCTO')"
                    :placeholder="t('TICKETS.NUEVA.COMPRA.PRODUCTO_PH')"
                  />
                  <Input
                    v-model="form.producto_referencia"
                    :label="t('TICKETS.NUEVA.COMPRA.REFERENCIA')"
                    :placeholder="t('TICKETS.NUEVA.COMPRA.REFERENCIA_PH')"
                  />
                </div>
              </div>
            </section>
          </div>

          <!-- Errores cerca del boton de accion: el de validacion de paso y el 422
               del backend. Antes el 422 estaba arriba (lejos del boton Crear) y el
               operador no veia por que fallaba la radicacion. -->
          <div
            v-if="errorPaso || errorBackend"
            class="px-4 py-3 mt-4 text-sm border rounded-lg border-n-ruby-6 bg-n-ruby-3 text-n-ruby-11"
          >
            {{ errorPaso || errorBackend }}
          </div>

          <!-- Pie: navegacion -->
          <div class="flex flex-wrap items-center justify-between gap-3 mt-5">
            <p class="text-xs text-n-slate-11">
              {{ t('TICKETS.NUEVA.PASO_DE', { n: paso, total: TOTAL_PASOS }) }}
              · <span class="text-n-blue-11">*</span>
              {{ t('TICKETS.NUEVA.OBLIGATORIOS') }}
            </p>
            <div class="flex gap-2">
              <Button
                v-if="paso > 1"
                faded
                color="slate"
                :label="t('TICKETS.NUEVA.ANTERIOR')"
                @click="anterior"
              />
              <Button
                v-if="paso < TOTAL_PASOS"
                class="!bg-n-blue-9 hover:!bg-n-blue-10"
                :label="t('TICKETS.NUEVA.CONTINUAR')"
                @click="continuar"
              />
              <Button
                v-else
                class="!bg-n-blue-9 hover:!bg-n-blue-10"
                :label="t('TICKETS.NUEVA.CREAR')"
                :is-loading="guardando"
                :disabled="guardando"
                @click="crear"
              />
            </div>
          </div>
        </div>

        <!-- Resumen lateral -->
        <aside class="xl:sticky xl:top-0">
          <section class="p-5 border rounded-lg border-n-weak bg-n-solid-1">
            <div class="flex items-center justify-between mb-4">
              <h2 class="mb-0 text-sm font-semibold text-n-slate-12">
                {{ t('TICKETS.NUEVA.RESUMEN.TITLE') }}
              </h2>
              <span class="text-xs text-n-slate-11">{{
                t('TICKETS.NUEVA.RESUMEN.BORRADOR')
              }}</span>
            </div>
            <dl class="flex flex-col gap-3 text-xs">
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.RESUMEN.ORIGEN') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ t('TICKETS.NUEVA.RESUMEN.MANUAL') }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.CASO.TIPO') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ tipoNombre || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.RESUMEN.CATEGORIA') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ categoriaDerivada || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.CASO.MOTIVO') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ motivoNombre || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.CASO.RESPONSABLE') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ responsableNombre || '—' }}
                </dd>
              </div>
            </dl>
            <hr class="my-4 border-n-weak" />
            <dl class="flex flex-col gap-3 text-xs">
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.CLIENTE.NOMBRE') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ form.cliente_nombre || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.COMPRA.FACTURA') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ form.numero_orden || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.COMPRA.CENTRO') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ form.centro_operacion_nombre || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.COMPRA.PRODUCTO') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ form.producto_nombre || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.DIRECCION.CIUDAD') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{ form.ciudad || '—' }}
                </dd>
              </div>
              <div class="flex justify-between gap-4">
                <dt class="text-n-slate-11">
                  {{ t('TICKETS.NUEVA.CASO.ADJUNTOS') }}
                </dt>
                <dd class="mb-0 text-end text-n-slate-12">
                  {{
                    t(
                      'TICKETS.NUEVA.RESUMEN.ADJUNTOS',
                      { n: adjuntos.length },
                      adjuntos.length
                    )
                  }}
                </dd>
              </div>
            </dl>
          </section>
        </aside>
      </div>
    </div>
  </div>
</template>

<style scoped>
/* MAN-02: los campos van en el beige del lienzo (canvas Nogal), como el mockup
   (control con bg-canvas). Los primitivos de components-next traen su propio fondo
   claro; aqui se unifican al fondo del tema para las tarjetas blancas. El token lo
   remapea el tema Nogal (--background-color), asi que por defecto queda claro. */
:deep(input),
:deep(select),
:deep(textarea) {
  background-color: rgb(var(--background-color));
}
/* Los Select de components-next traen el root con w-fit; en esta pagina deben
   llenar la columna como los Input (full width), segun el mockup. */
:deep(.w-fit.relative),
:deep(.w-fit.relative select) {
  width: 100%;
}
</style>
