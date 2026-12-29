<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { useRoute, useRouter } from 'vue-router';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import Helic3BudgetBar from 'dashboard/components-next/helic3/Helic3BudgetBar.vue';
import Helic3SourceBadge from 'dashboard/components-next/helic3/Helic3SourceBadge.vue';
// FMT-04: modal para generar formatos desde la garantia del expediente.
import GenerarFormatoModal from '../components/helic3/formatos/GenerarFormatoModal.vue';
import NuevaActividadModal from '../components/helic3/NuevaActividadModal.vue';
import AvisoVigenciaGarantia from '../components/helic3/AvisoVigenciaGarantia.vue';
import { fechaDMY } from 'dashboard/helper/helic3/fecha';
import { useMunicipios } from '../composables/helic3/useMunicipios';
// MAN-03: mismo dialogo de garantia del panel del chat, reusado en el detalle.
import GarantiaFormDialog from 'dashboard/components/widgets/conversation/GarantiaFormDialog.vue';
import FinalizarGarantiaModal from 'dashboard/components/widgets/conversation/helic3/FinalizarGarantiaModal.vue';

// Detalle del expediente (DET-01 + VIS-03). Consume el show (GET helic3/tickets/:id)
// que trae los dos relojes separados (PQR legal y garantia), la clasificacion, los
// datos con procedencia y la garantia con su presupuesto e items. Avanzar de proceso
// reusa tickets/avanzarGarantia (GAR-03): misma llamada del panel, otra vista.
const props = defineProps({
  id: { type: [Number, String], required: true },
});

const store = useStore();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();

const expediente = useMapGetter('pqrInbox/getCurrent');
const uiFlags = useMapGetter('pqrInbox/getUIFlags');
const agents = useMapGetter('agents/getAgents');
// MAN-03: catalogo de resultados (para "Resolver PQR") y ciudades/motivos de garantia.
const catalogos = useMapGetter('tickets/getCatalogos');
const documentos = useMapGetter('pqrInbox/getDocumentos');
const noEncontrado = ref(false);

// FMT-04: el modal de generar formatos se abre por ref desde el boton de la
// seccion de garantia. El permiso real lo hace cumplir el backend (403).
const generarModalRef = ref(null);
const abrirGenerarFormato = () => generarModalRef.value?.open();

// Archivo documental (EVI-02/EVI-03): se carga aparte de fetchOne para que un
// error puntual aqui no tumbe el resto del expediente ya cargado.
const cargarDocumentos = async () => {
  try {
    await store.dispatch('pqrInbox/fetchDocumentos', props.id);
  } catch (error) {
    useAlert(t('TICKETS.DETAIL.DOC_ERROR'));
  }
};

const cargar = async () => {
  noEncontrado.value = false;
  try {
    await store.dispatch('pqrInbox/fetchOne', props.id);
    cargarDocumentos();
  } catch (error) {
    noEncontrado.value = true;
  }
};

// CIU-04: catálogo DANE para editar la ciudad (composable compartido con el wizard).
// Declarado antes de onMounted, que dispara su carga.
const {
  cargar: cargarMunicipios,
  opciones: municipioOptions,
  etiqueta: etiquetaMunicipio,
  buscar: buscarMunicipio,
} = useMunicipios();

onMounted(() => {
  store.dispatch('agents/get');
  // MAN-03: el detalle no cargaba catalogos; se necesitan para resolver y abrir
  // garantia. Si fallan, se avisa (sin catalogos el selector queda vacio): mismo
  // criterio que cargarDocumentos, en vez de degradar en silencio.
  store
    .dispatch('tickets/getCatalogos')
    .catch(() => useAlert(t('TICKETS.RESOLVER.CATALOG_ERROR')));
  cargar();
  cargarMunicipios(); // CIU-04: catálogo de ciudades para el selector de la ficha
});
watch(() => props.id, cargar);

// refreshKey remonta los selectores para que vuelvan al valor real si el servidor
// rechaza el cambio (estado, responsable y avance de proceso).
const refreshKey = ref(0);
// Key propia del selector de "Resolver PQR": al elegir/cancelar vuelve al placeholder
// sin remontar los demas selectores de la pagina.
const resolverKey = ref(0);

// El menu "Estado" del panel Acciones gobierna la ETAPA de la PQR (no el status de
// Chatwoot). Solo son editables las etapas que no detienen el reloj; la final
// (Solucionado, detiene_reloj) se muestra deshabilitada y solo se alcanza al
// resolver (RES-01). El backend lo exige igual, esto es la cara visible de esa regla.
const etapaOptions = computed(() =>
  (catalogos.value?.etapas_pqr || []).map(etapa => ({
    value: etapa.id,
    label: etapa.nombre,
    disabled: etapa.detiene_reloj,
  }))
);

const assigneeOptions = computed(() => [
  { value: '', label: t('TICKETS.UNASSIGNED') },
  ...agents.value.map(a => ({ value: a.id, label: a.name })),
]);

const errorMsg = error =>
  error?.response?.status === 401
    ? t('TICKETS.UPDATE.FORBIDDEN')
    : t('TICKETS.UPDATE.ERROR');

const cambiarEtapa = async etapaId => {
  try {
    await store.dispatch('pqrInbox/actualizar', {
      id: props.id,
      data: { etapa_id: etapaId },
    });
    useAlert(t('TICKETS.UPDATE.SUCCESS'));
  } catch (error) {
    refreshKey.value += 1;
    useAlert(errorMsg(error));
  }
};

const reasignar = async assigneeId => {
  try {
    await store.dispatch('pqrInbox/asignar', {
      id: props.id,
      assigneeId: assigneeId || null,
    });
    useAlert(t('TICKETS.UPDATE.SUCCESS'));
  } catch (error) {
    refreshKey.value += 1;
    useAlert(errorMsg(error));
  }
};

// Volver a la bandeja conservando los filtros que venian en los query params.
const volverUrl = computed(() => ({
  name: 'tickets_index',
  params: { accountId: route.params.accountId },
  query: route.query,
}));

// Abrir la conversacion de origen: se navega por display_id (lo que Chatwoot
// expone como id de conversacion), no por el id de base de datos.
const conversacionUrl = computed(() =>
  expediente.value?.conversation_display_id
    ? {
        name: 'inbox_conversation',
        params: {
          accountId: route.params.accountId,
          conversation_id: expediente.value.conversation_display_id,
        },
      }
    : null
);

// La clasificacion la propone el agente de IA cuando el expediente nace de un bot
// (origen ia/captain); en ese caso se marca la tarjeta con el badge IA.
const clasificacionEsIA = computed(() =>
  ['ia', 'captain', 'bot'].includes(expediente.value?.origen)
);

const ciudad = computed(() => expediente.value?.datos?.ciudad?.valor || null);

const garantia = computed(() => expediente.value?.garantia || null);

// COR-05: aviso antes de avanzar un proceso si el cliente no tiene un correo
// valido registrado (ni en la ficha ni en el contacto de la conversacion) --
// el envio automatico (COR-02) no va a poder notificarlo. Solo aplica con
// garantia abierta: una PQR sin garantia no dispara estos correos.
const sinCorreoCliente = computed(
  () => !!garantia.value && !expediente.value?.correo_cliente
);
// El % y la barra los calcula el componente compartido Helic3BudgetBar (VIS-04);
// aqui solo queda el color del punto del encabezado.
const presupuestoDotClass = computed(
  () =>
    ({
      verde: 'bg-n-teal-9',
      amarillo: 'bg-n-amber-9',
      rojo: 'bg-n-ruby-9',
    })[garantia.value?.presupuesto?.semaforo] || 'bg-n-slate-9'
);

// La garantia cierra cuando el backend sella cerrada_at (todos los items en un
// proceso terminal). Cerrada: se oculta el selector de avance.
const garantiaCerrada = computed(() => !!garantia.value?.cerrada_at);
const numProductos = computed(() => garantia.value?.items?.length || 0);

// Linea de proceso: el catalogo de procesos activos, marcando el vigente
// (proceso_visible) y el terminal. Sin historial por proceso (eso llega con
// EVT-01, ya en esta entrega en la rama de Samuel): es la ruta del proceso, no
// una bitacora.
const procesoTimeline = computed(() => {
  const g = garantia.value;
  if (!g?.procesos) return [];
  const vigenteId = g.proceso_visible?.id;
  return g.procesos.map(p => ({
    id: p.id,
    nombre: p.nombre,
    esVigente: p.id === vigenteId,
    esTerminal: p.es_terminal,
  }));
});

// Procesos destino para el selector de cada producto (catalogo activo).
const procesoOptions = computed(() =>
  (garantia.value?.procesos || []).map(p => ({ value: p.id, label: p.nombre }))
);

const itemEstado = item =>
  item.resuelto_at
    ? {
        text: t('TICKETS.DETAIL.ITEM_RESOLVED'),
        cls: 'bg-n-teal-3 text-n-teal-11',
      }
    : {
        text: t('TICKETS.DETAIL.ITEM_IN_PROGRESS'),
        cls: 'bg-n-blue-3 text-n-blue-11',
      };

// GAR-08: modal de la observacion de cierre (finalizar / agregar / editar).
const finalizarModalRef = ref(null);

// El movimiento CIERRA el radicado si el proceso elegido es terminal y este es el
// ultimo producto pendiente (los demas ya resolvieron). Es el gate del modal; el
// backend es la red de seguridad (422). Espeja Garantia#resuelta? del backend.
const movimientoCierra = (item, procesoId) => {
  const proceso = (garantia.value?.procesos || []).find(
    p => p.id === procesoId
  );
  if (!proceso?.es_terminal) return false;
  const otrosPendientes = (garantia.value?.items || []).filter(
    i => i.id !== item.id && !i.resuelto_at
  );
  return otrosPendientes.length === 0;
};

// El error (p.ej. 422) se deja subir para que el modal lo muestre y no se cierre.
const avanzarConObservacion = async (item, procesoId, observacion) => {
  await store.dispatch('tickets/avanzarGarantia', {
    garantiaId: garantia.value.id,
    itemId: item.id,
    procesoId,
    observacion,
  });
  await store.dispatch('pqrInbox/fetchOne', props.id);
  useAlert(t('TICKETS.WARRANTY.ADVANCED'));
};

// Avanzar un producto de proceso: misma llamada del panel (GAR-03). Al terminar,
// se refresca el expediente con datos del servidor (no se recalcula en cliente).
const avanzarItem = async (item, procesoId) => {
  if (!procesoId || procesoId === item.proceso?.id) return;
  // GAR-08: si cierra, pedir primero la observacion obligatoria en el modal.
  if (movimientoCierra(item, procesoId)) {
    // Se difiere a la siguiente macrotarea: abrir el modal directamente desde el
    // evento 'change' del <select> nativo hace que el clic que lo dispara llegue
    // al detector de clic-afuera del Dialog y lo cierre en el acto. Al diferir,
    // ese clic se evalua con el modal aun cerrado (no-op) y luego abre limpio.
    setTimeout(() => {
      finalizarModalRef.value?.open({
        title: t('TICKETS.GARANTIA_CIERRE.TITLE'),
        onConfirm: observacion =>
          avanzarConObservacion(item, procesoId, observacion),
        // cancelar deja el producto donde estaba: revertir el selector a su valor real
        onCancel: () => {
          refreshKey.value += 1;
        },
      });
    }, 0);
    return;
  }
  try {
    await store.dispatch('tickets/avanzarGarantia', {
      garantiaId: garantia.value.id,
      itemId: item.id,
      procesoId,
    });
    await store.dispatch('pqrInbox/fetchOne', props.id);
    // COR-05: el envio del correo es asincrono (job), asi que el toast solo
    // puede avisar lo que ya se sabe en este momento -- si hay a donde
    // notificar o no. El resultado real (enviado/por que no) queda en la
    // bitacora cuando el job corra.
    useAlert(
      t(
        expediente.value?.correo_cliente
          ? 'TICKETS.WARRANTY.ADVANCED_NOTIFICARA'
          : 'TICKETS.WARRANTY.ADVANCED_SIN_CORREO'
      )
    );
  } catch (error) {
    refreshKey.value += 1;
    useAlert(
      error?.response?.status === 401
        ? t('TICKETS.UPDATE.FORBIDDEN')
        : t('TICKETS.WARRANTY.ERROR')
    );
  }
};

// Anexar/corregir la observacion de una garantia YA cerrada (figura 2 y 3). El
// error se deja subir al modal.
const anexarObservacionCierre = async observacion => {
  await store.dispatch('tickets/agregarObservacionCierreGarantia', {
    garantiaId: garantia.value.id,
    observacion,
  });
  await store.dispatch('pqrInbox/fetchOne', props.id);
  useAlert(t('TICKETS.GARANTIA_CIERRE.SAVED'));
};

const abrirAgregarObservacion = () =>
  finalizarModalRef.value?.open({
    title: t('TICKETS.GARANTIA_CIERRE.TITLE_ADD'),
    onConfirm: anexarObservacionCierre,
  });

const abrirEditarObservacion = () =>
  finalizarModalRef.value?.open({
    title: t('TICKETS.GARANTIA_CIERRE.TITLE_EDIT'),
    texto: garantia.value?.observacion_cierre || '',
    onConfirm: anexarObservacionCierre,
  });

// === MAN-03: resolver la PQR desde el detalle + editar la ficha ===
// Reutiliza tickets/resolver y GarantiaFormDialog (lo mismo que el panel del chat),
// para que una PQR manual (sin conversacion) tambien se pueda resolver aqui.
const garantiaDialogRef = ref(null);

const respondida = computed(() => !!expediente.value?.respondida_at);
const propuestaPendiente = computed(
  () => !!expediente.value?.resultado_propuesto_id
);
// Se oculta cuando la PQR ya quedo respondida o ya abrio garantia. NO cuando solo
// hay un resultado aplicado: "Trasladada a otra area" (y cualquier resultado que no
// cierra ni abre garantia) deja la PQR viva, y como la PQR manual no tiene panel de
// chat, este selector es la UNICA forma de ponerle luego el resultado final; si se
// ocultara, la PQR se venceria sola. Re-resolver no duplica nada: AbrirGarantia es
// idempotente y Resolver solo registra las transiciones que de verdad ocurren.
const yaResuelta = computed(() => respondida.value || !!garantia.value);

const resultadoOptions = computed(() =>
  (catalogos.value.resultados || []).map(r => ({
    value: r.id,
    label: r.aprobacion_humana
      ? `${r.nombre} ${t('TICKETS.RESOLUTION.NEEDS_APPROVAL')}`
      : r.nombre,
  }))
);

// Tras resolver/registrar hay que recargar el detalle: esas acciones viven en el
// store tickets (mutan tickets.records), no en el expediente que lee pqrInbox.
const refrescar = () => store.dispatch('pqrInbox/fetchOne', props.id);

const resolver = async resultadoId => {
  try {
    await store.dispatch('tickets/resolver', { id: props.id, resultadoId });
    await refrescar();
    useAlert(t('TICKETS.RESOLUTION.SUCCESS'));
  } catch (error) {
    // El selector ya se reseteo en onResultadoElegido (quien siempre llama aqui),
    // asi que no hace falta volver a incrementar resolverKey.
    useAlert(errorMsg(error));
  }
};

const onResultadoElegido = resultadoId => {
  resolverKey.value += 1; // el selector vuelve al placeholder si el server rechaza o se cancela
  if (!resultadoId) return;
  const resultado = (catalogos.value.resultados || []).find(
    r => r.id === resultadoId
  );
  if (resultado?.abre_garantia) {
    const d = expediente.value?.datos || {};
    garantiaDialogRef.value?.open(expediente.value, resultadoId, {
      // ERP-15: una fila por producto de la ficha; fallback al producto unico si no hay lista.
      productos: d.productos || [],
      producto_nombre: d.producto_nombre?.valor || '',
      producto_referencia: d.producto_referencia?.valor || '',
      municipio_id: d.municipio_id || null,
      // GAR-06: contexto de solo lectura; el detalle ya no se pide en el modal.
      detalle_nombre: d.detalle_tipificado?.valor?.nombre || '',
      radicado: expediente.value?.numero_radicado || '',
      cliente_nombre: d.cliente_nombre?.valor || '',
      resultado_nombre: resultado.nombre,
    });
  } else {
    resolver(resultadoId);
  }
};

// El dialogo ya muestra el toast de exito al resolver; aqui solo recargamos.
const onGarantiaResuelta = () => refrescar();

const irADecisiones = () =>
  router.push({
    name: 'helic3_pqr_decisiones',
    params: { accountId: route.params.accountId },
  });

// Ficha editable: el operador corrige la ficha; queda con fuente humano (la mas
// alta) via tickets/registrarDatos, y se recarga el expediente. Un campo que se deja
// vacio NO borra el anterior: el backend ignora los vacios (igual que el panel).
const hoyISO = new Date().toISOString().slice(0, 10);
const CAMPOS_FICHA = [
  {
    key: 'cliente_nombre',
    label: 'TICKETS.DATA.FIELDS.CLIENTE_NOMBRE',
    type: 'text',
  },
  {
    key: 'cliente_telefono',
    label: 'TICKETS.DATA.FIELDS.CLIENTE_TELEFONO',
    type: 'text',
  },
  {
    key: 'cliente_email',
    label: 'TICKETS.DATA.FIELDS.CLIENTE_EMAIL',
    type: 'email',
  },
  { key: 'cedula', label: 'TICKETS.DATA.FIELDS.CEDULA', type: 'text' },
  { key: 'direccion', label: 'TICKETS.DATA.FIELDS.DIRECCION', type: 'text' },
  // CIU-04: la ciudad ya no se teclea; se elige un municipio del catálogo (ComboBox
  // aparte, abajo) y el backend deriva la ciudad. Por eso no está en este v-for.
  {
    key: 'factura_numero',
    label: 'TICKETS.DATA.FIELDS.FACTURA_NUMERO',
    type: 'text',
  },
  {
    key: 'factura_fecha',
    label: 'TICKETS.DATA.FIELDS.FACTURA_FECHA',
    type: 'date',
  },
  {
    key: 'producto_nombre',
    label: 'TICKETS.DATA.FIELDS.PRODUCTO_NOMBRE',
    type: 'text',
  },
  {
    key: 'producto_referencia',
    label: 'TICKETS.DATA.FIELDS.PRODUCTO_REFERENCIA',
    type: 'text',
  },
  {
    key: 'centro_operacion_nombre',
    label: 'TICKETS.DATA.FIELDS.CENTRO_OPERACION',
    type: 'text',
  },
];
// Etiquetas ya traducidas (reactivas al idioma), para que la plantilla no use una
// clave i18n dinamica — mismo criterio que datosLista.
const camposFichaEdit = computed(() =>
  CAMPOS_FICHA.map(c => ({ ...c, label: t(c.label) }))
);
// GAR-06: la garantia no se abre sin detalle tipificado, asi que se puede elegir aqui.
const detalleOptions = computed(() =>
  (catalogos.value.detalles_tipificados || []).map(d => ({
    value: d.id,
    label: d.nombre,
  }))
);
const editandoFicha = ref(false);
const guardandoFicha = ref(false); // la accion vive en el store tickets, no en pqrInbox
const fichaEdit = ref({});
const fichaOriginal = ref({}); // snapshot al abrir, para mandar SOLO lo que cambió
// Label del selector de ciudad: el municipio elegido o, si es un municipio inactivo de
// un caso viejo que ya no está en el catálogo, la ciudad en texto que la ficha ya trae.
const municipioLabelFicha = computed(
  () =>
    etiquetaMunicipio(fichaEdit.value.municipio_id) ||
    expediente.value?.datos?.ciudad?.valor ||
    ''
);
const abrirEdicionFicha = () => {
  const d = expediente.value?.datos || {};
  const snapshot = {
    ...Object.fromEntries(
      CAMPOS_FICHA.map(c => [c.key, d[c.key]?.valor || ''])
    ),
    detalle_tipificado_id: d.detalle_tipificado?.valor?.id || '',
    // CIU-04: el municipio que respalda la ciudad (plano, no { valor, fuente }).
    municipio_id: d.municipio_id || '',
    // DET-02: la observacion es ticket.description (no un campo de la ficha).
    observacion: expediente.value?.description || '',
  };
  fichaEdit.value = { ...snapshot };
  fichaOriginal.value = snapshot;
  editandoFicha.value = true;
};
const guardarFicha = async () => {
  // Solo los campos que el operador tocó (y quedaron con valor): registrarDatos
  // re-sella como fuente "humano" (la mas alta) lo que reciba, asi que mandar la
  // ficha entera congelaria como humano datos de IA/ERP que el operador ni miró y
  // bloquearia su refresco. Un campo que se deja vacio no se manda (el backend lo
  // ignoraria igual). Se recorta el valor (igual que el panel) para no persistir
  // espacios sobrantes que luego romperian los cruces por cedula con el ERP.
  const datos = Object.fromEntries(
    CAMPOS_FICHA.map(c => c.key)
      .map(k => [k, (fichaEdit.value[k] ?? '').trim()])
      .filter(([k, v]) => v && v !== fichaOriginal.value[k])
  );
  // GAR-06: el detalle es catalogo (id, no texto): se manda solo si se eligio otro.
  const detalleId = fichaEdit.value.detalle_tipificado_id;
  if (detalleId && detalleId !== fichaOriginal.value.detalle_tipificado_id) {
    datos.detalle_tipificado_id = detalleId;
  }
  // CIU-04: la ciudad es catalogo (municipio_id, no texto): se manda solo si cambió.
  const municipioId = fichaEdit.value.municipio_id;
  if (municipioId && municipioId !== fichaOriginal.value.municipio_id) {
    datos.municipio_id = municipioId;
  }
  // DET-02: la observacion es ticket.description; se guarda por tickets/update
  // (otro endpoint), solo si cambió, igual que los campos de la ficha.
  const obsNueva = (fichaEdit.value.observacion ?? '').trim();
  const obsCambio = obsNueva !== (fichaOriginal.value.observacion ?? '');

  if (!Object.keys(datos).length && !obsCambio) {
    editandoFicha.value = false; // no cambió nada: no molestamos al backend
    return;
  }
  guardandoFicha.value = true;
  try {
    if (Object.keys(datos).length) {
      await store.dispatch('tickets/registrarDatos', { id: props.id, datos });
    }
    if (obsCambio) {
      await store.dispatch('tickets/update', {
        id: props.id,
        description: obsNueva,
      });
    }
    await refrescar();
    editandoFicha.value = false;
    useAlert(t('TICKETS.DATA.SAVED'));
  } catch (error) {
    // El 422 de validacion (p. ej. fecha de compra futura) trae el motivo real en
    // data.message; se muestra en vez del generico.
    useAlert(error?.response?.data?.message || errorMsg(error));
  } finally {
    guardandoFicha.value = false;
  }
};

// La PQR de categoria Informacion no tiene plazo legal: no se pinta reloj, y no
// genera radicado (queda fuera del conteo frente a la SIC).
const tieneReloj = computed(
  () =>
    !!expediente.value?.plazo_respuesta_vence_at || !!expediente.value?.semaforo
);
const sinRadicado = computed(
  () => !!expediente.value && !expediente.value.numero_radicado
);
const escalamiento = computed(() => expediente.value?.escalamiento || null);

const estaVencido = computed(
  () =>
    !expediente.value?.reloj_detenido &&
    typeof expediente.value?.dias_habiles_restantes === 'number' &&
    expediente.value.dias_habiles_restantes < 0
);

const diasVencido = computed(() =>
  Math.abs(expediente.value?.dias_habiles_restantes ?? 0)
);

const semaforoDotClass = computed(
  () =>
    ({
      verde: 'bg-n-teal-9',
      amarillo: 'bg-n-amber-9',
      rojo: 'bg-n-ruby-9',
    })[expediente.value?.semaforo] || 'bg-n-slate-9'
);

const relojTag = computed(() => {
  if (expediente.value?.reloj_detenido) {
    return {
      text: t('TICKETS.DETAIL.CLOCK_STOPPED'),
      cls: 'bg-n-teal-3 text-n-teal-11',
    };
  }
  if (estaVencido.value) {
    return {
      text: t('TICKETS.DETAIL.CLOCK_OVERDUE_TAG'),
      cls: 'bg-n-ruby-3 text-n-ruby-11',
    };
  }
  const tono =
    {
      verde: 'bg-n-teal-3 text-n-teal-11',
      amarillo: 'bg-n-amber-3 text-n-amber-11',
      rojo: 'bg-n-ruby-3 text-n-ruby-11',
    }[expediente.value?.semaforo] || 'bg-n-slate-3 text-n-slate-11';
  return { text: t('TICKETS.DETAIL.CLOCK_RUNNING'), cls: tono };
});

const clasificacion = computed(() => {
  const e = expediente.value;
  if (!e) return [];
  return [
    {
      label: t('TICKETS.DETAIL.RADICADO'),
      valor: e.numero_radicado,
      mono: true,
    },
    { label: t('TICKETS.DETAIL.CATEGORY'), valor: e.categoria?.nombre },
    { label: t('TICKETS.DETAIL.TYPE'), valor: e.tipo?.nombre },
    { label: t('TICKETS.DETAIL.MOTIVE'), valor: e.motivo_pqr?.nombre },
    { label: t('TICKETS.DETAIL.STAGE'), valor: e.etapa?.nombre },
    { label: t('TICKETS.DETAIL.RESULT'), valor: e.resultado?.nombre },
  ];
});

// Fecha SIN hora (columna :date, p. ej. "2026-01-15"): se ancla a medianoche LOCAL
// para que new Date no la interprete en UTC y reste un dia en husos negativos (CO).
const formatFechaSolo = iso =>
  iso ? new Date(`${iso}T00:00:00`).toLocaleDateString() : null;

// GAR-09: vigencia de la garantía calculada por el backend; el aviso de "Datos del
// caso" solo la pinta. null cuando el expediente no es de garantía o falta el parámetro.
const vigenciaGarantia = computed(
  () => expediente.value?.vigencia_garantia || null
);

// GAR-09: etiqueta junto a la fila "Fecha de compra" (color por estado).
const TAGS_VIGENCIA = {
  dentro: { key: 'TICKETS.DATA.VIGENCIA.DENTRO_TAG', clase: 'text-n-teal-11' },
  fuera: { key: 'TICKETS.DATA.VIGENCIA.FUERA_TAG', clase: 'text-n-ruby-11' },
  sin_fecha_compra: {
    key: 'TICKETS.DATA.VIGENCIA.SIN_FECHA_TAG',
    clase: 'text-n-amber-11',
  },
};
const vigenciaTag = computed(
  () => TAGS_VIGENCIA[vigenciaGarantia.value?.estado] || null
);

// Datos del caso con procedencia (DAT-01): cada campo trae { valor, fuente }.
// El badge lo pinta Helic3SourceBadge (VIS-04), extraido del panel para que el
// panel, la bandeja y el expediente no lo copien cada uno por su lado.
const datosLista = computed(() => {
  const d = expediente.value?.datos || {};
  const campos = [
    { key: 'cliente_nombre', label: t('TICKETS.DATA.FIELDS.CLIENTE_NOMBRE') },
    {
      key: 'cliente_telefono',
      label: t('TICKETS.DATA.FIELDS.CLIENTE_TELEFONO'),
    },
    { key: 'cliente_email', label: t('TICKETS.DATA.FIELDS.CLIENTE_EMAIL') },
    { key: 'cedula', label: t('TICKETS.DATA.FIELDS.CEDULA') },
    { key: 'direccion', label: t('TICKETS.DATA.FIELDS.DIRECCION') },
    { key: 'ciudad', label: t('TICKETS.DATA.FIELDS.CIUDAD') },
    { key: 'factura_numero', label: t('TICKETS.DATA.FIELDS.FACTURA_NUMERO') },
    { key: 'factura_fecha', label: t('TICKETS.DATA.FIELDS.FACTURA_FECHA') },
    { key: 'producto_nombre', label: t('TICKETS.DATA.FIELDS.PRODUCTO_NOMBRE') },
    {
      key: 'producto_referencia',
      label: t('TICKETS.DATA.FIELDS.PRODUCTO_REFERENCIA'),
    },
    {
      key: 'centro_operacion_nombre',
      label: t('TICKETS.DATA.FIELDS.CENTRO_OPERACION'),
    },
  ];
  const filas = campos.map(c => ({
    key: c.key,
    label: c.label,
    valor:
      c.key === 'factura_fecha'
        ? formatFechaSolo(d[c.key]?.valor)
        : (d[c.key]?.valor ?? null),
    // '' y no null: Helic3SourceBadge tipa fuente como String.
    fuente: d[c.key]?.fuente ?? '',
  }));
  // DET-02: la fila "Detalle" se reemplaza por la observacion del caso, que se
  // muestra en su propio bloque de ancho completo (ver template), no como fila.
  return filas;
});

const siguienteAccion = computed(() => {
  if (expediente.value?.reloj_detenido) return t('TICKETS.DETAIL.NEXT_FROZEN');
  if (garantia.value) {
    return t('TICKETS.DETAIL.NEXT_WARRANTY', {
      process: garantia.value.proceso_visible?.nombre || '—',
    });
  }
  return t('TICKETS.DETAIL.NEXT_ANSWER');
});

// Actividad (EVI-03, 7.3): la bitacora real del expediente (EVT-01), con autor
// y origen por evento -- ya no son los cuatro sellos derivados que este
// componente inventaba. clasificada/proceso_avanzado no tienen productor
// todavia (hueco conocido de EVT-01); su titulo ya esta listo para cuando lo
// tengan.
const TITULOS_EVENTO = {
  radicada: 'TICKETS.DETAIL.ACT_FILED',
  clasificada: 'TICKETS.DETAIL.ACT_CLASIFICADA',
  resultado_propuesto: 'TICKETS.DETAIL.ACT_RESULTADO_PROPUESTO',
  resultado_aplicado: 'TICKETS.DETAIL.ACT_RESULTADO_APLICADO',
  garantia_abierta: 'TICKETS.DETAIL.ACT_WARRANTY',
  proceso_avanzado: 'TICKETS.DETAIL.ACT_PROCESO_AVANZADO',
  respondida: 'TICKETS.DETAIL.ACT_ANSWERED',
  evidencia_adjuntada: 'TICKETS.DETAIL.ACT_EVIDENCIA_ADJUNTADA',
  formato_generado: 'TICKETS.DETAIL.ACT_FORMATO_GENERADO',
  etapa_cambiada: 'TICKETS.DETAIL.ACT_ETAPA_CAMBIADA',
  garantia_finalizada: 'TICKETS.DETAIL.ACT_GARANTIA_FINALIZADA',
  // COR-05: el correo al cliente tambien queda en la bitacora, con la razon
  // exacta cuando no salio.
  correo_enviado: 'TICKETS.DETAIL.ACT_CORREO_ENVIADO',
  correo_no_enviado: 'TICKETS.DETAIL.ACT_CORREO_NO_ENVIADO',
};

// claves i18n literales para el motivo de un correo_no_enviado (el linter no
// admite claves dinamicas); mismos motivos que Helic3::Correos::NotificarCliente::MOTIVOS.
const MOTIVOS_CORREO_NO_ENVIADO = {
  sin_correo: 'TICKETS.DETAIL.ACT_CORREO_MOTIVO_SIN_CORREO',
  smtp_error: 'TICKETS.DETAIL.ACT_CORREO_MOTIVO_SMTP_ERROR',
  bandeja_no_configurada:
    'TICKETS.DETAIL.ACT_CORREO_MOTIVO_BANDEJA_NO_CONFIGURADA',
  correos_desactivados: 'TICKETS.DETAIL.ACT_CORREO_MOTIVO_CORREOS_DESACTIVADOS',
  garantia_negada: 'TICKETS.DETAIL.ACT_CORREO_MOTIVO_GARANTIA_NEGADA',
};

// ACT-01: un solo historial con los eventos del sistema y las actividades de
// seguimiento que registran las personas, del mas nuevo al mas antiguo. La key
// es tipo + id: dos filas con el mismo titulo (dos "Resultado aplicado", dos
// llamadas) son filas distintas.
const actividad = computed(() => {
  const eventos = (expediente.value?.eventos ?? []).map(evento => ({
    key: `evento-${evento.id}`,
    id: evento.id,
    titulo: t(TITULOS_EVENTO[evento.tipo] || evento.tipo),
    detalle:
      evento.tipo === 'correo_no_enviado'
        ? t(
            MOTIVOS_CORREO_NO_ENVIADO[evento.payload?.motivo] ||
              evento.payload?.motivo
          )
        : null,
    autor:
      evento.actor?.name ||
      evento.payload?.actor_nombre ||
      t(
        evento.origen === 'agente'
          ? 'TICKETS.DETAIL.ACT_BY_AGENT'
          : 'TICKETS.DETAIL.ACT_BY_TEAM'
      ),
    at: evento.created_at,
    seguimiento: false,
  }));
  const seguimientos = (expediente.value?.actividades ?? []).map(act => ({
    key: `actividad-${act.id}`,
    id: act.id,
    titulo: act.titulo,
    detalle: act.detalle,
    autor: act.autor_nombre || t('TICKETS.DETAIL.ACT_BY_TEAM'),
    at: act.created_at,
    seguimiento: true,
  }));
  return [...eventos, ...seguimientos].sort(
    (a, b) => new Date(b.at) - new Date(a.at) || b.id - a.id
  );
});

// Cerrada muestra las mas recientes; clic en el titulo (o en "Ver las N") despliega todas.
const ACTIVIDAD_VISIBLES = 4;
const actividadAbierta = ref(false);
const actividadVisible = computed(() =>
  actividadAbierta.value
    ? actividad.value
    : actividad.value.slice(0, ACTIVIDAD_VISIBLES)
);
const alternarActividad = () => {
  actividadAbierta.value = !actividadAbierta.value;
};
// el detalle de un seguimiento va cortado a dos lineas; clic en la fila lo muestra completo
const detallesAbiertos = ref(new Set());
const alternarDetalle = key => {
  const abiertos = new Set(detallesAbiertos.value);
  if (abiertos.has(key)) abiertos.delete(key);
  else abiertos.add(key);
  detallesAbiertos.value = abiertos;
};
const nuevaActividadRef = ref(null);

// Documentos (EVI-03, 7.1): el formato de garantia sigue siendo un renglon
// derivado y deshabilitado (su generacion es la Semana 3); los documentos
// reales (evidencias del cliente + cargas del operador) llegan de
// pqrInbox/getDocumentos, ya sincronizados por el backend.
const formatoGarantia = computed(() => {
  const proceso = garantia.value?.proceso_visible?.nombre;
  return proceso
    ? { nombre: t('TICKETS.DETAIL.DOC_FORMAT', { process: proceso }) }
    : null;
});

const esImagen = tipo => Boolean(tipo?.startsWith('image/'));

const iconoDocumento = tipo => {
  if (esImagen(tipo)) return 'i-lucide-image';
  if (tipo?.startsWith('video/')) return 'i-lucide-video';
  if (tipo === 'application/pdf') return 'i-lucide-file-text';
  return 'i-lucide-file';
};

// Los documentos-imagen vivos se muestran como tarjetas con PREVIEW (como el
// mockup); el resto (PDF, otros, o imagenes cuyo archivo se borro del chat) se
// listan como renglon con icono.
const documentosImagen = computed(() =>
  documentos.value.filter(
    doc => !doc.archivo_eliminado && esImagen(doc.tipo_archivo) && doc.url
  )
);
const documentosOtros = computed(() =>
  documentos.value.filter(
    doc => doc.archivo_eliminado || !esImagen(doc.tipo_archivo) || !doc.url
  )
);

const remitenteDeDocumento = doc =>
  doc.remitente?.nombre ||
  t(
    doc.origen === 'agente'
      ? 'TICKETS.DETAIL.ACT_BY_AGENT'
      : 'TICKETS.DETAIL.ACT_BY_TEAM'
  );

// Carga manual (EVI-03, 7.2): input de archivo nativo, sin componente de
// subida propio (esta pantalla no compone un mensaje de conversacion, el
// composable useFileUpload no encaja aqui).
const archivoInputRef = ref(null);
const notaSubida = ref('');

const abrirSelectorDeArchivo = () => archivoInputRef.value?.click();

const subirArchivo = async event => {
  const [archivo] = event.target.files;
  event.target.value = '';
  if (!archivo) return;

  const formData = new FormData();
  formData.append('archivo', archivo);
  if (notaSubida.value) formData.append('descripcion', notaSubida.value);

  try {
    await store.dispatch('pqrInbox/subirDocumento', { id: props.id, formData });
    notaSubida.value = '';
    useAlert(t('TICKETS.DETAIL.DOC_UPLOAD_SUCCESS'));
  } catch (error) {
    useAlert(t('TICKETS.DETAIL.DOC_UPLOAD_ERROR'));
  }
};

const formatFecha = valor =>
  valor ? new Date(valor).toLocaleDateString() : '—';

// el historial muestra fecha y hora: dos gestiones del mismo dia se distinguen
const formatFechaHora = valor =>
  valor
    ? new Date(valor).toLocaleString(undefined, {
        dateStyle: 'short',
        timeStyle: 'short',
      })
    : '—';
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-background">
    <header
      class="flex items-center gap-3 px-6 py-4 border-b border-n-weak bg-n-slate-3 shrink-0"
    >
      <router-link :to="volverUrl">
        <Button
          icon="i-lucide-arrow-left"
          :label="t('TICKETS.DETAIL.BACK')"
          variant="ghost"
          color="slate"
          size="sm"
        />
      </router-link>
      <h1 class="font-serif text-2xl font-medium text-n-slate-12">
        {{ t('TICKETS.DETAIL.TITLE') }}
      </h1>
    </header>

    <div
      v-if="uiFlags.isFetchingItem && !expediente"
      class="flex items-center justify-center py-16 text-n-slate-11"
    >
      <Spinner :size="24" />
    </div>

    <div
      v-else-if="noEncontrado || !expediente"
      class="flex flex-col items-center justify-center gap-2 py-16 text-n-slate-11"
    >
      <Icon icon="i-lucide-file-question" class="size-8 text-n-slate-9" />
      {{ t('TICKETS.DETAIL.NOT_FOUND') }}
    </div>

    <div v-else class="flex flex-col w-full max-w-[1600px] gap-6 p-6 mx-auto">
      <!-- Cabecera del expediente: radicado, subtitulo y abrir conversacion -->
      <section class="flex flex-wrap items-end gap-3">
        <div class="flex flex-col gap-1 min-w-0">
          <h2 class="mb-0 text-xl font-bold tracking-tight text-n-slate-12">
            {{ expediente.numero_radicado || t('TICKETS.INBOX.NO_RADICADO') }}
          </h2>
          <p class="mb-0 text-sm text-n-slate-11">
            {{
              [expediente.title, ciudad, expediente.assignee?.name]
                .filter(Boolean)
                .join(' · ')
            }}
          </p>
        </div>
        <div class="flex-1" />
        <router-link v-if="conversacionUrl" :to="conversacionUrl">
          <Button
            icon="i-lucide-messages-square"
            :label="t('TICKETS.DETAIL.OPEN_CONVERSATION')"
            variant="outline"
            color="slate"
            size="sm"
          />
        </router-link>
      </section>

      <!-- Avisos de reglas legales -->
      <section
        v-if="sinRadicado"
        class="flex items-start gap-2 p-3 text-sm rounded-lg text-n-blue-11 bg-n-blue-3"
      >
        <Icon icon="i-lucide-info" class="mt-0.5 size-4 shrink-0" />
        {{ t('TICKETS.DETAIL.INFO_NOTICE') }}
      </section>
      <section
        v-if="escalamiento"
        class="flex items-start gap-2 p-3 text-sm rounded-lg text-n-amber-11 bg-n-amber-3"
      >
        <Icon icon="i-lucide-triangle-alert" class="mt-0.5 size-4 shrink-0" />
        {{
          t('TICKETS.DETAIL.ESCALATION_NOTICE', { escalation: escalamiento })
        }}
      </section>
      <section
        v-if="sinCorreoCliente"
        data-testid="aviso-sin-correo"
        class="flex items-start gap-2 p-3 text-sm rounded-lg text-n-amber-11 bg-n-amber-3"
      >
        <Icon icon="i-lucide-mail-warning" class="mt-0.5 size-4 shrink-0" />
        {{ t('TICKETS.DETAIL.SIN_CORREO_NOTICE') }}
      </section>

      <div class="grid grid-cols-1 gap-6 min-[1100px]:grid-cols-5">
        <!-- Columna izquierda: expediente legal + garantia -->
        <div class="flex flex-col gap-6 min-[1100px]:col-span-3">
          <!-- PQR · expediente legal -->
          <section
            class="flex flex-col gap-4 p-4 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <div
              class="flex items-start justify-between gap-2 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              <div class="flex flex-col gap-0.5 min-w-0">
                <div class="flex items-center gap-2">
                  <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
                    {{ t('TICKETS.DETAIL.LEGAL_TITLE') }}
                  </h3>
                  <Helic3SourceBadge v-if="clasificacionEsIA" fuente="ia" />
                </div>
                <p class="mb-0 text-xs text-n-slate-10">
                  {{ t('TICKETS.DETAIL.LEGAL_SUBTITLE') }}
                </p>
              </div>
              <span
                class="inline-flex items-center self-start gap-1.5 px-2 py-0.5 text-xs font-medium rounded-md shrink-0"
                :class="relojTag.cls"
              >
                <span class="rounded-full size-1.5 bg-current" />
                {{ relojTag.text }}
              </span>
            </div>

            <dl class="grid grid-cols-2 gap-x-6 gap-y-3 sm:grid-cols-3">
              <div
                v-for="campo in clasificacion"
                :key="campo.label"
                class="flex flex-col gap-0.5 min-w-0"
              >
                <dt class="text-xs text-n-slate-10">{{ campo.label }}</dt>
                <dd
                  class="mb-0 text-sm font-medium text-n-slate-12"
                  :class="campo.mono ? 'tabular-nums' : ''"
                >
                  {{ campo.valor || t('TICKETS.INBOX.PENDING') }}
                </dd>
              </div>
            </dl>

            <!-- Reloj legal de la PQR (15 dias habiles SIC) -->
            <div
              v-if="tieneReloj"
              class="flex flex-col gap-2 p-3 rounded-lg bg-n-alpha-1"
            >
              <div
                class="flex items-center gap-2"
                :class="expediente.reloj_detenido ? 'opacity-70' : ''"
              >
                <span
                  class="rounded-full size-2.5 shrink-0"
                  :class="semaforoDotClass"
                />
                <span
                  v-if="expediente.reloj_detenido"
                  class="text-sm text-n-slate-11"
                >
                  {{
                    t('TICKETS.DETAIL.CLOCK_FROZEN', {
                      days: expediente.dias_habiles_restantes,
                    })
                  }}
                </span>
                <span
                  v-else-if="estaVencido"
                  class="text-sm font-medium text-n-ruby-11"
                >
                  {{ t('TICKETS.DETAIL.CLOCK_OVERDUE', { days: diasVencido }) }}
                </span>
                <span v-else class="text-sm text-n-slate-11">
                  {{
                    t('TICKETS.DETAIL.CLOCK_REMAINING', {
                      days: expediente.dias_habiles_restantes,
                    })
                  }}
                </span>
              </div>
              <dl
                class="grid grid-cols-1 text-sm sm:grid-cols-3 gap-x-6 gap-y-1"
              >
                <div class="flex justify-between gap-2">
                  <dt class="text-n-slate-11">
                    {{ t('TICKETS.DETAIL.FILED_AT') }}
                  </dt>
                  <dd class="mb-0 font-medium text-n-slate-12">
                    {{ formatFecha(expediente.radicada_at) }}
                  </dd>
                </div>
                <div class="flex justify-between gap-2">
                  <dt class="text-n-slate-11">
                    {{ t('TICKETS.DETAIL.DUE_AT') }}
                  </dt>
                  <dd class="mb-0 font-medium text-n-slate-12">
                    {{ formatFecha(expediente.plazo_respuesta_vence_at) }}
                  </dd>
                </div>
                <div class="flex justify-between gap-2">
                  <dt class="text-n-slate-11">
                    {{ t('TICKETS.DETAIL.ANSWERED_AT') }}
                  </dt>
                  <dd class="mb-0 font-medium text-n-slate-12">
                    {{ formatFecha(expediente.respondida_at) }}
                  </dd>
                </div>
              </dl>
            </div>
          </section>

          <!-- MAN-03: resolver la PQR desde el detalle (mismo endpoint/flujo que el
               panel del chat). Oculto si ya tiene resultado aplicado o esta respondida.
               Si el agente dejo una propuesta, se avisa y se enlaza a Decisiones en vez
               de resolver en paralelo (la cola de aprobacion es la unica fuente de verdad). -->
          <section
            v-if="!yaResuelta"
            class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
            data-testid="bloque-resolver"
          >
            <h3
              class="mb-0 text-sm font-semibold text-n-slate-12 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              {{ t('TICKETS.RESOLVER.TITLE') }}
            </h3>
            <template v-if="propuestaPendiente">
              <p class="flex items-start gap-2 mb-0 text-sm text-n-amber-11">
                <Icon icon="i-lucide-clock" class="mt-0.5 size-4 shrink-0" />
                {{ t('TICKETS.RESOLVER.PROPOSAL_PENDING') }}
              </p>
              <Button
                :label="t('TICKETS.RESOLVER.GO_TO_DECISIONS')"
                icon="i-lucide-arrow-right"
                sm
                faded
                class="self-start"
                @click="irADecisiones"
              />
            </template>
            <template v-else>
              <p class="mb-0 text-xs text-n-slate-11">
                {{ t('TICKETS.RESOLVER.HINT') }}
              </p>
              <Select
                :key="`resolver-${resolverKey}`"
                :options="resultadoOptions"
                :model-value="expediente.resultado?.id ?? ''"
                :placeholder="t('TICKETS.RESOLVER.PLACEHOLDER')"
                @update:model-value="onResultadoElegido"
              />
            </template>
          </section>

          <!-- Garantia (GAR-02/03): expediente operativo, reloj de 30 dias habiles -->
          <section
            v-if="garantia"
            class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
            data-testid="bloque-garantia"
          >
            <div
              class="flex items-center justify-between gap-2 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              <div class="flex items-center gap-2">
                <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
                  {{ t('TICKETS.DETAIL.WARRANTY') }}
                </h3>
                <span class="text-sm tabular-nums text-n-slate-11">
                  {{ garantia.numero_radicado }}
                </span>
              </div>
              <span
                v-if="garantiaCerrada"
                class="px-2 py-0.5 text-xs font-medium rounded-md bg-n-teal-3 text-n-teal-11"
              >
                {{ t('TICKETS.WARRANTY.CLOSED') }}
              </span>
              <span
                v-else-if="garantia.proceso_visible"
                class="px-2 py-0.5 text-xs font-medium rounded-md bg-n-blue-3 text-n-blue-11"
              >
                {{ garantia.proceso_visible.nombre }}
              </span>
            </div>

            <!-- FMT-04: generar un formato (PDF) desde esta garantia. El backend
                 valida el permiso; el modal muestra el error si no se puede. -->
            <Button
              sm
              faded
              icon="i-lucide-file-text"
              :label="t('TICKETS.GENERAR_FORMATO.TITLE')"
              data-testid="btn-generar-formato"
              class="self-start"
              @click="abrirGenerarFormato"
            />

            <dl class="grid grid-cols-2 gap-x-6 gap-y-3 sm:grid-cols-3">
              <div class="flex flex-col gap-0.5 min-w-0">
                <dt class="text-xs text-n-slate-10">
                  {{ t('TICKETS.DETAIL.CITY') }}
                </dt>
                <dd class="mb-0 text-sm font-medium text-n-slate-12">
                  {{ garantia.cobertura_ciudad?.nombre || '—' }}
                  <span v-if="garantia.cobertura_ciudad?.tecnico_propio">
                    · {{ t('TICKETS.DETAIL.OWN_TECH') }}
                  </span>
                </dd>
              </div>
              <div class="flex flex-col gap-0.5 min-w-0">
                <dt class="text-xs text-n-slate-10">
                  {{ t('TICKETS.DETAIL.ASSIGNEE') }}
                </dt>
                <dd class="mb-0 text-sm font-medium text-n-slate-12">
                  {{ expediente.assignee?.name || t('TICKETS.UNASSIGNED') }}
                </dd>
              </div>
              <div class="flex flex-col gap-0.5 min-w-0">
                <dt class="text-xs text-n-slate-10">
                  {{ t('TICKETS.DETAIL.PRODUCTS') }}
                </dt>
                <dd
                  class="mb-0 text-sm font-medium tabular-nums text-n-slate-12"
                >
                  {{ numProductos }}
                </dd>
              </div>
            </dl>

            <!-- Presupuesto: barra con consumidos y saldo sobre los dias habiles -->
            <div v-if="garantia.presupuesto" class="flex flex-col gap-1.5">
              <div
                class="flex items-center justify-between text-xs text-n-slate-11"
              >
                <span class="flex items-center gap-1.5">
                  <span
                    class="rounded-full size-2 shrink-0"
                    :class="presupuestoDotClass"
                  />
                  {{ t('TICKETS.DETAIL.BUDGET') }}
                </span>
                <span class="tabular-nums">
                  {{
                    t('TICKETS.DETAIL.BUDGET_USAGE', {
                      used: garantia.presupuesto.consumidos,
                      left: garantia.presupuesto.saldo,
                      total: garantia.presupuesto_dias_habiles,
                    })
                  }}
                </span>
              </div>
              <Helic3BudgetBar
                :consumidos="garantia.presupuesto.consumidos"
                :total="garantia.presupuesto_dias_habiles"
                :semaforo="garantia.presupuesto.semaforo"
                hide-label
              />
            </div>

            <!-- Linea de proceso -->
            <div v-if="procesoTimeline.length" class="flex flex-col gap-2">
              <span class="text-xs font-medium text-n-slate-11">
                {{ t('TICKETS.DETAIL.TIMELINE') }}
              </span>
              <ol class="grid grid-cols-2 gap-x-4 gap-y-1.5">
                <li
                  v-for="paso in procesoTimeline"
                  :key="paso.id"
                  class="flex items-center gap-2.5 text-sm"
                >
                  <span
                    class="rounded-full size-2 shrink-0"
                    :class="paso.esVigente ? 'bg-n-brand' : 'bg-n-slate-6'"
                  />
                  <span
                    :class="
                      paso.esVigente
                        ? 'font-medium text-n-slate-12'
                        : 'text-n-slate-11'
                    "
                  >
                    {{ paso.nombre }}
                  </span>
                  <span
                    v-if="paso.esTerminal"
                    class="px-1.5 py-0.5 text-[10px] font-medium rounded bg-n-slate-3 text-n-slate-10"
                  >
                    {{ t('TICKETS.DETAIL.STEP_TERMINAL') }}
                  </span>
                </li>
              </ol>
            </div>

            <!-- Productos del radicado, con estado y selector de proceso destino -->
            <div class="flex flex-col gap-2">
              <span class="text-xs font-medium text-n-slate-11">
                {{ t('TICKETS.DETAIL.PRODUCTS') }}
              </span>
              <div
                v-for="item in garantia.items || []"
                :key="item.id"
                class="flex flex-col gap-2 p-2.5 text-sm rounded-lg bg-n-alpha-1"
              >
                <div class="flex items-start justify-between gap-2">
                  <div class="flex flex-col gap-0.5 min-w-0">
                    <p class="mb-0 font-medium text-n-slate-12">
                      {{ item.producto_nombre }}
                      <span
                        v-if="item.producto_referencia"
                        class="text-n-slate-11"
                      >
                        · {{ item.producto_referencia }}
                      </span>
                    </p>
                    <p class="mb-0 text-xs text-n-slate-11">
                      {{
                        [
                          item.motivo_garantia?.nombre,
                          item.detalle_tipificado?.nombre,
                          item.proceso?.nombre,
                        ]
                          .filter(Boolean)
                          .join(' · ')
                      }}
                    </p>
                  </div>
                  <span
                    class="px-2 py-0.5 text-xs font-medium rounded-md shrink-0"
                    :class="itemEstado(item).cls"
                  >
                    {{ itemEstado(item).text }}
                  </span>
                </div>
                <!-- Avanzar de proceso: misma llamada del panel (GAR-03). Solo si
                     la garantia no esta cerrada. -->
                <label
                  v-if="!garantiaCerrada && procesoOptions.length"
                  class="flex flex-col gap-1"
                >
                  <span class="text-sm font-semibold text-n-slate-12">
                    {{ t('TICKETS.WARRANTY.PROCESS_LABEL') }}
                  </span>
                  <Select
                    :key="`proc-${item.id}-${refreshKey}`"
                    :options="procesoOptions"
                    :model-value="item.proceso?.id ?? ''"
                    :placeholder="t('TICKETS.WARRANTY.PROCESS_PLACEHOLDER')"
                    @update:model-value="
                      procesoId => avanzarItem(item, procesoId)
                    "
                  />
                </label>
              </div>
              <p v-if="!garantiaCerrada" class="mb-0 text-xs text-n-amber-11">
                {{ t('TICKETS.DETAIL.BUDGET_NO_RESET') }}
              </p>
            </div>

            <!-- GAR-08: observacion de finalizacion de la garantia cerrada.
                 Con texto -> figura 2 (bloque + editar); sin texto (cerrada antes
                 del despliegue) -> figura 3 (agregar). -->
            <div
              v-if="garantiaCerrada"
              class="flex flex-col gap-1.5 p-3 border rounded-lg"
              :class="
                garantia.observacion_cierre
                  ? 'border-n-teal-6 bg-n-teal-2'
                  : 'border-dashed border-n-amber-6 bg-n-amber-2'
              "
            >
              <div class="flex items-center justify-between gap-2">
                <span
                  class="text-xs font-semibold"
                  :class="
                    garantia.observacion_cierre
                      ? 'text-n-teal-11'
                      : 'text-n-amber-11'
                  "
                >
                  {{
                    garantia.observacion_cierre
                      ? t('TICKETS.WARRANTY.OBS_BLOCK_TITLE')
                      : t('TICKETS.WARRANTY.OBS_NONE_TITLE')
                  }}
                </span>
                <button
                  type="button"
                  data-testid="btn-observacion-cierre"
                  class="text-xs font-medium shrink-0 text-n-blue-11 hover:underline"
                  @click="
                    garantia.observacion_cierre
                      ? abrirEditarObservacion()
                      : abrirAgregarObservacion()
                  "
                >
                  {{
                    garantia.observacion_cierre
                      ? t('TICKETS.WARRANTY.OBS_EDIT')
                      : t('TICKETS.WARRANTY.OBS_ADD')
                  }}
                </button>
              </div>
              <template v-if="garantia.observacion_cierre">
                <p class="mb-0 text-sm whitespace-pre-line text-n-slate-12">
                  {{ garantia.observacion_cierre }}
                </p>
                <span class="text-xs text-n-slate-10">
                  {{
                    t('TICKETS.WARRANTY.OBS_META', {
                      autor: garantia.observacion_cierre_por || '—',
                      fecha: formatFechaHora(garantia.observacion_cierre_at),
                    })
                  }}
                </span>
              </template>
              <p v-else class="mb-0 text-xs text-n-slate-11">
                {{ t('TICKETS.WARRANTY.OBS_NONE_HINT') }}
              </p>
            </div>

            <!-- FMT-04: modal de generacion; se abre con el boton de arriba. -->
            <GenerarFormatoModal ref="generarModalRef" :ticket-id="props.id" />
            <!-- GAR-08: modal de la observacion de cierre (finalizar/agregar/editar). -->
            <FinalizarGarantiaModal ref="finalizarModalRef" />
          </section>

          <!-- Aviso cuando la PQR no abrio garantia (abre_garantia: nunca) -->
          <section
            v-else
            class="flex items-center gap-2 p-3 text-sm rounded-lg text-n-slate-11 bg-n-alpha-1"
          >
            <Icon
              icon="i-lucide-shield-off"
              class="size-4 text-n-slate-9 shrink-0"
            />
            {{ t('TICKETS.DETAIL.NO_WARRANTY') }}
          </section>

          <!-- MAN-03: dialogo de garantia (el mismo del panel). Se abre cuando el
               resultado elegido abre garantia; al confirmar, recarga el expediente. -->
          <GarantiaFormDialog
            ref="garantiaDialogRef"
            @resolved="onGarantiaResuelta"
          />
        </div>

        <!-- Columna derecha: siguiente accion, acciones, datos, actividad y documentos -->
        <div class="flex flex-col gap-6 min-[1100px]:col-span-2">
          <section
            class="flex flex-col gap-2 p-4 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <h3
              class="mb-0 text-sm font-semibold text-n-slate-12 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              {{ t('TICKETS.DETAIL.NEXT_ACTION') }}
            </h3>
            <p class="mb-0 text-sm text-n-slate-11">{{ siguienteAccion }}</p>
          </section>

          <section
            class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <h3
              class="mb-0 text-sm font-semibold text-n-slate-12 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              {{ t('TICKETS.DETAIL.OPERATOR_ACTIONS') }}
            </h3>
            <div class="flex flex-col gap-1">
              <span class="text-xs text-n-slate-11">{{
                t('TICKETS.DETAIL.STAGE')
              }}</span>
              <!-- Caso resuelto (reloj detenido): la etapa queda en solo lectura. No
                   se reabre desde aqui para no dejar la etapa operativa con el reloj
                   ya detenido (incoherente). Reabrir, si Jhan lo aprueba, iria por
                   otra accion explicita. -->
              <Select
                :key="`etapa-${refreshKey}`"
                :options="etapaOptions"
                :model-value="expediente.etapa ? expediente.etapa.id : ''"
                :disabled="expediente.reloj_detenido"
                @update:model-value="cambiarEtapa"
              />
            </div>
            <div class="flex flex-col gap-1">
              <span class="text-xs text-n-slate-11">{{
                t('TICKETS.DETAIL.ASSIGNEE')
              }}</span>
              <Select
                :key="`assignee-${refreshKey}`"
                :options="assigneeOptions"
                :model-value="expediente.assignee ? expediente.assignee.id : ''"
                @update:model-value="reasignar"
              />
            </div>
          </section>

          <!-- Datos del caso con procedencia (badges IA / ERP / Manual) -->
          <section
            class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <div
              class="flex items-center justify-between gap-2 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              <h3 class="mb-0 text-sm font-semibold text-n-slate-12">
                {{ t('TICKETS.DATA.TITLE') }}
              </h3>
              <!-- MAN-03: editar la ficha a mano. El dato corregido queda con fuente
                   "Manual" (la de mas peso), via tickets/registrarDatos. -->
              <Button
                v-if="!editandoFicha"
                :label="t('TICKETS.DATA.EDIT')"
                icon="i-lucide-pencil"
                xs
                faded
                @click="abrirEdicionFicha"
              />
            </div>

            <!-- GAR-09: aviso de vigencia de garantía, solo en modo lectura. -->
            <AvisoVigenciaGarantia
              v-if="!editandoFicha"
              :vigencia="vigenciaGarantia"
            />

            <!-- Lectura -->
            <dl v-if="!editandoFicha" class="grid grid-cols-2 gap-x-4 gap-y-3">
              <div
                v-for="dato in datosLista"
                :key="dato.label"
                class="flex flex-col gap-0.5 min-w-0"
              >
                <dt class="text-xs text-n-slate-10">{{ dato.label }}</dt>
                <dd
                  class="flex flex-wrap items-center gap-2 mb-0 text-sm font-medium text-n-slate-12"
                >
                  <template v-if="dato.valor">
                    <span class="min-w-0 break-words">{{ dato.valor }}</span>
                    <Helic3SourceBadge :fuente="dato.fuente" />
                  </template>
                  <span v-else class="text-n-slate-11">
                    {{ t('TICKETS.INBOX.PENDING') }}
                  </span>
                  <!-- GAR-09: etiqueta de vigencia junto a la fecha de compra. -->
                  <span
                    v-if="dato.key === 'factura_fecha' && vigenciaTag"
                    class="text-xs font-medium"
                    :class="vigenciaTag.clase"
                  >
                    {{ t(vigenciaTag.key) }}
                  </span>
                </dd>
                <!-- GAR-09: dos líneas de contexto bajo la fecha de compra. -->
                <div
                  v-if="dato.key === 'factura_fecha' && vigenciaGarantia"
                  class="text-xs leading-snug text-n-slate-10"
                >
                  <template
                    v-if="vigenciaGarantia.estado === 'sin_fecha_compra'"
                  >
                    {{ t('TICKETS.DATA.VIGENCIA.SIN_FECHA_SUB') }}
                  </template>
                  <template v-else>
                    <p class="mb-0">
                      {{
                        t('TICKETS.DATA.VIGENCIA.AMPARO_HASTA', {
                          hasta: fechaDMY(vigenciaGarantia.amparo_hasta),
                        })
                      }}
                    </p>
                    <p class="mb-0">
                      {{
                        t('TICKETS.DATA.VIGENCIA.RADICADO', {
                          fecha: fechaDMY(vigenciaGarantia.fecha_radicacion),
                        })
                      }}
                    </p>
                  </template>
                </div>
              </div>
              <!-- DET-02: la observacion (ticket.description) ocupa toda la fila,
                   con el texto completo y los saltos de linea, sin badge. -->
              <div class="flex flex-col gap-0.5 min-w-0 col-span-2">
                <dt class="text-xs text-n-slate-10">
                  {{ t('TICKETS.DATA.FIELDS.OBSERVACION') }}
                </dt>
                <dd
                  class="mb-0 text-sm font-medium break-words text-n-slate-12 whitespace-pre-line"
                >
                  <template v-if="expediente?.description">
                    {{ expediente.description }}
                  </template>
                  <span v-else class="text-n-slate-11">
                    {{ t('TICKETS.DATA.SIN_OBSERVACION') }}
                  </span>
                </dd>
              </div>
            </dl>

            <!-- Edicion (MAN-03): un campo vacio NO borra el anterior (el backend
                 ignora los vacios). La fecha de factura no puede ser futura. -->
            <form
              v-else
              class="flex flex-col gap-3"
              @submit.prevent="guardarFicha"
            >
              <Input
                v-for="campo in camposFichaEdit"
                :key="campo.key"
                v-model="fichaEdit[campo.key]"
                :type="campo.type"
                :label="campo.label"
                :max="campo.type === 'date' ? hoyISO : ''"
                size="sm"
              />
              <!-- CIU-04: la ciudad se elige del catálogo DANE (manda municipio_id). Un
                   municipio inactivo de un caso viejo conserva su ciudad vía display-label. -->
              <label class="flex flex-col gap-1">
                <span class="text-sm font-medium text-n-slate-12">
                  {{ t('TICKETS.DATA.FIELDS.CIUDAD') }}
                </span>
                <ComboBox
                  v-model="fichaEdit.municipio_id"
                  data-testid="combo-ciudad-ficha"
                  :options="municipioOptions"
                  :display-label="municipioLabelFicha"
                  :placeholder="t('TICKETS.DATA.FIELDS.CIUDAD')"
                  use-api-results
                  class="!w-full [&>div]:w-full [&>div>button]:w-full"
                  @open="buscarMunicipio('')"
                  @search="buscarMunicipio"
                />
              </label>
              <label class="flex flex-col gap-1">
                <span class="text-sm font-medium text-n-slate-12">
                  {{ t('TICKETS.DATA.FIELDS.DETALLE') }}
                </span>
                <Select
                  v-model="fichaEdit.detalle_tipificado_id"
                  data-testid="select-detalle-ficha"
                  class="!w-full [&>select]:w-full"
                  :options="detalleOptions"
                  :placeholder="t('TICKETS.DATA.DETAIL_PLACEHOLDER')"
                />
              </label>
              <!-- DET-02: corregir la observacion del caso (ticket.description). -->
              <label class="flex flex-col gap-1">
                <span class="text-sm font-medium text-n-slate-12">
                  {{ t('TICKETS.DATA.FIELDS.OBSERVACION') }}
                </span>
                <textarea
                  v-model="fichaEdit.observacion"
                  data-testid="textarea-observacion"
                  rows="3"
                  class="p-2 text-sm border rounded border-n-weak bg-n-alpha-black1"
                />
              </label>
              <div class="flex justify-end gap-2">
                <Button
                  :label="t('TICKETS.DATA.CANCEL')"
                  sm
                  faded
                  type="button"
                  @click="editandoFicha = false"
                />
                <Button
                  :label="t('TICKETS.DATA.SAVE')"
                  sm
                  type="submit"
                  :is-loading="guardandoFicha"
                />
              </div>
            </form>
          </section>

          <!-- Actividad (EVT-01 + ACT-01): eventos del sistema y seguimiento de las
               personas en un solo historial. Siempre visible: es donde vive el +. -->
          <section
            data-testid="seccion-actividad"
            class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <div
              class="flex items-center justify-between gap-2 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              <button
                type="button"
                data-testid="titulo-actividad"
                class="flex items-center gap-1.5 p-0 text-sm font-semibold bg-transparent border-0 text-n-slate-12"
                :aria-expanded="actividadAbierta"
                @click="alternarActividad"
              >
                {{ t('TICKETS.DETAIL.ACTIVITY') }}
                <span
                  v-if="actividad.length"
                  class="font-normal text-n-slate-10 tabular-nums"
                >
                  {{
                    t('TICKETS.DETAIL.ACTIVITY_COUNT', { n: actividad.length })
                  }}
                </span>
                <Icon
                  v-if="actividad.length > ACTIVIDAD_VISIBLES"
                  icon="i-lucide-chevron-down"
                  class="transition-transform size-4 text-n-slate-10"
                  :class="{ 'rotate-180': actividadAbierta }"
                />
              </button>
              <Button
                data-testid="btn-nueva-actividad"
                icon="i-lucide-plus"
                color="blue"
                faded
                sm
                :aria-label="t('TICKETS.ACTIVIDAD.NEW_TITLE')"
                @click="nuevaActividadRef.open()"
              />
            </div>

            <p v-if="!actividad.length" class="mb-0 text-sm text-n-slate-11">
              {{ t('TICKETS.DETAIL.ACTIVITY_EMPTY') }}
            </p>
            <ol v-else class="flex flex-col gap-3 mb-0">
              <li
                v-for="hito in actividadVisible"
                :key="hito.key"
                data-testid="hito"
                class="flex gap-2.5"
              >
                <span
                  class="mt-1.5 rounded-full size-2 shrink-0"
                  :class="hito.seguimiento ? 'bg-n-blue-9' : 'bg-n-teal-9'"
                />
                <div
                  class="flex flex-col gap-0.5 min-w-0"
                  :class="{
                    'cursor-pointer rounded focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand':
                      hito.seguimiento,
                  }"
                  :role="hito.seguimiento ? 'button' : undefined"
                  :tabindex="hito.seguimiento ? 0 : undefined"
                  :aria-expanded="
                    hito.seguimiento
                      ? detallesAbiertos.has(hito.key)
                      : undefined
                  "
                  @click="hito.seguimiento && alternarDetalle(hito.key)"
                  @keydown.enter.prevent="
                    hito.seguimiento && alternarDetalle(hito.key)
                  "
                  @keydown.space.prevent="
                    hito.seguimiento && alternarDetalle(hito.key)
                  "
                >
                  <span
                    class="flex flex-wrap items-center gap-1.5 text-sm text-n-slate-12"
                  >
                    <span class="min-w-0 break-words">{{ hito.titulo }}</span>
                    <span
                      v-if="hito.seguimiento"
                      class="px-1.5 py-0.5 text-xs rounded-md bg-n-blue-3 text-n-blue-11"
                    >
                      {{ t('TICKETS.DETAIL.ACTIVITY_FOLLOW_UP') }}
                    </span>
                  </span>
                  <span
                    v-if="hito.detalle"
                    data-testid="hito-detalle"
                    class="text-sm whitespace-pre-line break-words text-n-slate-11"
                    :class="{ 'line-clamp-2': !detallesAbiertos.has(hito.key) }"
                  >
                    {{ hito.detalle }}
                  </span>
                  <span class="text-xs text-n-slate-10">
                    {{ hito.autor }} · {{ formatFechaHora(hito.at) }}
                  </span>
                </div>
              </li>
            </ol>
            <Button
              v-if="actividad.length > ACTIVIDAD_VISIBLES"
              data-testid="ver-todas-actividad"
              link
              sm
              color="blue"
              class="self-start"
              :label="
                actividadAbierta
                  ? t('TICKETS.DETAIL.ACTIVITY_SHOW_LESS')
                  : t('TICKETS.DETAIL.ACTIVITY_SHOW_ALL', {
                      n: actividad.length,
                    })
              "
              @click="alternarActividad"
            />
            <NuevaActividadModal
              ref="nuevaActividadRef"
              :ticket-id="props.id"
            />
          </section>

          <!-- Documentos (EVI-03): evidencias del cliente + cargas del operador,
               mas el formato de garantia (aun deshabilitado, es la Semana 3) -->
          <section
            class="flex flex-col gap-3 p-4 border rounded-xl border-n-weak bg-n-solid-1"
          >
            <h3
              class="mb-0 text-sm font-semibold text-n-slate-12 pb-3 -mx-4 px-4 border-b border-n-weak"
            >
              {{ t('TICKETS.DETAIL.DOCUMENTS') }}
            </h3>

            <p
              v-if="!documentos.length && !formatoGarantia"
              class="mb-0 text-xs text-n-slate-10"
            >
              {{ t('TICKETS.DETAIL.DOC_EMPTY') }}
            </p>

            <!-- Evidencias con imagen: tarjeta con PREVIEW (como el mockup). -->
            <div v-if="documentosImagen.length" class="grid grid-cols-2 gap-3">
              <a
                v-for="doc in documentosImagen"
                :key="doc.id"
                :href="doc.url"
                target="_blank"
                rel="noopener noreferrer"
                class="flex flex-col overflow-hidden transition-colors border rounded-lg border-n-weak bg-n-alpha-1 hover:border-n-slate-6"
              >
                <img
                  :src="doc.url"
                  class="object-cover w-full h-28 bg-n-alpha-2"
                  alt=""
                  loading="lazy"
                />
                <div class="flex flex-col gap-0.5 p-2 min-w-0">
                  <span class="text-xs font-medium truncate text-n-slate-12">
                    {{ doc.titulo }}
                  </span>
                  <span class="text-xs truncate text-n-slate-10">
                    {{ remitenteDeDocumento(doc) }} ·
                    {{ formatFecha(doc.ocurrido_at) }}
                  </span>
                </div>
              </a>
            </div>

            <div
              v-for="doc in documentosOtros"
              :key="doc.id"
              class="flex items-center gap-2.5 p-2.5 text-sm rounded-lg bg-n-alpha-1"
            >
              <img
                v-if="
                  !doc.archivo_eliminado &&
                  esImagen(doc.tipo_archivo) &&
                  doc.url
                "
                :src="doc.url"
                class="rounded-md size-8 shrink-0 object-cover"
                alt=""
              />
              <Icon
                v-else
                :icon="
                  doc.archivo_eliminado
                    ? 'i-lucide-file-x'
                    : iconoDocumento(doc.tipo_archivo)
                "
                class="shrink-0 size-5 text-n-slate-10"
              />
              <div class="flex flex-col min-w-0 grow">
                <span class="truncate text-n-slate-12">{{ doc.titulo }}</span>
                <span class="text-xs text-n-slate-11">
                  <template v-if="doc.archivo_eliminado">
                    {{ t('TICKETS.DETAIL.DOC_DELETED') }}
                  </template>
                  <template v-else>
                    {{ remitenteDeDocumento(doc) }} ·
                    {{ formatFecha(doc.ocurrido_at) }}
                  </template>
                </span>
              </div>
              <span
                v-if="doc.archivo_eliminado"
                v-tooltip="t('TICKETS.DETAIL.DOC_DELETED_TOOLTIP')"
                class="inline-flex"
              >
                <Button
                  icon="i-lucide-download"
                  variant="faded"
                  color="slate"
                  size="xs"
                  disabled
                />
              </span>
              <a
                v-else
                :href="doc.url"
                target="_blank"
                rel="noopener noreferrer"
              >
                <Button
                  v-tooltip="t('TICKETS.DETAIL.DOC_DOWNLOAD')"
                  icon="i-lucide-download"
                  variant="faded"
                  color="slate"
                  size="xs"
                />
              </a>
            </div>

            <div
              v-if="formatoGarantia"
              class="flex items-center justify-between gap-2 p-2.5 text-sm rounded-lg bg-n-alpha-1"
            >
              <span class="min-w-0 break-words text-n-slate-12">
                {{ formatoGarantia.nombre }}
              </span>
              <span
                v-tooltip="t('TICKETS.DETAIL.DOC_DISABLED')"
                class="inline-flex"
              >
                <Button
                  icon="i-lucide-download"
                  variant="faded"
                  color="slate"
                  size="xs"
                  disabled
                />
              </span>
            </div>

            <div class="flex flex-col gap-2 pt-2 border-t border-n-weak">
              <Input
                v-model="notaSubida"
                size="sm"
                :placeholder="t('TICKETS.DETAIL.DOC_UPLOAD_NOTE_PLACEHOLDER')"
              />
              <input
                ref="archivoInputRef"
                type="file"
                class="hidden"
                @change="subirArchivo"
              />
              <Button
                :label="t('TICKETS.DETAIL.DOC_UPLOAD_BUTTON')"
                icon="i-lucide-upload"
                variant="faded"
                color="slate"
                size="xs"
                :is-loading="uiFlags.isUploadingDocumento"
                @click="abrirSelectorDeArchivo"
              />
            </div>
          </section>
        </div>
      </div>
    </div>
  </div>
</template>
