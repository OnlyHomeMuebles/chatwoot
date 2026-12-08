import { onBeforeUnmount, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';

// BAN-08: estado de la Bandeja de PQR (filtros, busqueda, orden y pagina) con la
// URL como unica fuente. Los nombres de la query son los mismos del endpoint
// (GET helic3/pqr) y de Exportar; la pagina va como `page`. La pestaña no tiene
// parametro propio: se deduce de sin_responder y etapa_id. Lo usan la barra de
// filtros (BAN-09), los menus de columna (BAN-10) y el panel (BAN-11).

const esId = valor => /^[1-9]\d*$/.test(valor);
const esVerdadero = valor => valor === 'true';
const unoDe = lista => valor => lista.includes(valor);
const conTexto = valor => valor.trim() !== '';
// AAAA-MM-DD de una fecha que exista (2026-02-30 no pasa).
const esFecha = valor => {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(valor)) return false;
  const fecha = new Date(`${valor}T00:00:00Z`);
  return (
    !Number.isNaN(fecha.getTime()) && fecha.toISOString().startsWith(valor)
  );
};

// Valores que entiende el endpoint (Helic3::Bandeja::Filtros, BAN-05).
export const SIN_ASIGNAR = 'sin_asignar';
export const ESTADOS_GARANTIA = [
  'en_proceso',
  'finalizada',
  'sin_garantia',
  'con_garantia',
];
export const PLAZOS = [
  'vencida',
  'vence_pronto',
  'en_plazo',
  'respondida_en_plazo',
  'respondida_fuera_plazo',
];
export const CANALES = ['whatsapp', 'instagram', 'messenger', 'manual'];
export const CREADO_POR = ['agente', 'asesor', 'migrado'];
export const AMPAROS = ['dentro', 'fuera', 'sin_fecha'];
export const COLUMNAS_ORDENABLES = [
  'cliente',
  'radicado',
  'motivo',
  'etapa',
  'garantia',
  'vencimiento',
  'responsable',
  'motivo_frecuencia',
  'responsable_frecuencia',
];
// Columna de la bandeja a la que pertenece un orden (motivo_frecuencia → motivo).
export const columnaDeOrden = sort => sort.replace(/_frecuencia$/, '');
const DIRECCIONES = ['asc', 'desc'];
// Espera de los filtros que se escriben a mano (busqueda, factura, producto).
export const ESPERA_TEXTO_MS = 300;

// Valor vacio y validador de cada filtro. Un valor que no pasa se descarta. Los
// de lista ([]) aceptan varios valores (canal=whatsapp&canal=manual).
const FILTROS = {
  categoria_id: { vacio: '', valido: esId },
  tipo_id: { vacio: '', valido: esId },
  motivo_pqr_id: { vacio: '', valido: esId },
  detalle_tipificado_id: { vacio: '', valido: esId },
  etapa_id: { vacio: '', valido: esId },
  garantia_estado: { vacio: '', valido: unoDe(ESTADOS_GARANTIA) },
  garantia_proceso_id: { vacio: '', valido: esId },
  plazo: { vacio: '', valido: unoDe(PLAZOS) },
  vence_desde: { vacio: '', valido: esFecha },
  vence_hasta: { vacio: '', valido: esFecha },
  radicada_desde: { vacio: '', valido: esFecha },
  radicada_hasta: { vacio: '', valido: esFecha },
  assignee_id: { vacio: '', valido: v => esId(v) || v === SIN_ASIGNAR },
  mine: { vacio: false, valido: esVerdadero },
  ciudad: { vacio: '', valido: conTexto },
  centro_operacion: { vacio: '', valido: conTexto },
  canal: { vacio: [], valido: unoDe(CANALES) },
  creado_por: { vacio: [], valido: unoDe(CREADO_POR) },
  compra_desde: { vacio: '', valido: esFecha },
  compra_hasta: { vacio: '', valido: esFecha },
  amparo: { vacio: '', valido: unoDe(AMPAROS) },
  factura: { vacio: '', valido: conTexto },
  producto: { vacio: '', valido: conTexto },
  q: { vacio: '', valido: conTexto },
  vencidas: { vacio: false, valido: esVerdadero },
  sin_responder: { vacio: false, valido: esVerdadero },
};

// Los que se escriben a mano esperan a que el usuario deje de teclear.
const CON_ESPERA = ['q', 'factura', 'producto'];
const INMEDIATAS = Object.keys(FILTROS).filter(c => !CON_ESPERA.includes(c));

export const vacioDe = clave => {
  const { vacio } = FILTROS[clave];
  return Array.isArray(vacio) ? [] : vacio;
};

const filtrosVacios = () =>
  Object.fromEntries(
    Object.keys(FILTROS).map(clave => [clave, vacioDe(clave)])
  );

export const estaActivo = valor =>
  Array.isArray(valor) ? valor.length > 0 : valor !== '' && valor !== false;

// La query de vue-router trae texto o listas de texto.
const comoTexto = valor =>
  Array.isArray(valor) ? valor.map(String) : String(valor);
const mismaQuery = (a, b) => {
  const claves = Object.keys(a);
  return (
    claves.length === Object.keys(b).length &&
    claves.every(
      clave =>
        b[clave] !== undefined &&
        JSON.stringify(comoTexto(b[clave])) === JSON.stringify(a[clave])
    )
  );
};

/**
 * @param {Function} alCambiar recibe la consulta (filtros, orden y pagina) cada
 *   vez que cambia la vista, para recargar.
 */
export function useFiltrosBandeja(alCambiar) {
  const route = useRoute();
  const router = useRouter();

  const filtros = reactive(filtrosVacios());
  const orden = reactive({ sort: '', direction: '' });
  const pagina = ref(1);

  const restaurar = query => {
    const texto = clave =>
      typeof query[clave] === 'string' ? query[clave] : null;
    Object.entries(FILTROS).forEach(([clave, { vacio, valido }]) => {
      if (Array.isArray(vacio)) {
        const lista = [query[clave]].flat().filter(v => typeof v === 'string');
        filtros[clave] = [...new Set(lista.filter(valido))];
        return;
      }
      const valor = texto(clave);
      const aceptado = valor !== null && valido(valor);
      if (!aceptado) filtros[clave] = vacio;
      else filtros[clave] = typeof vacio === 'boolean' ? true : valor;
    });
    const sort = texto('sort');
    const direction = texto('direction');
    orden.sort = COLUMNAS_ORDENABLES.includes(sort) ? sort : '';
    if (orden.sort)
      orden.direction = DIRECCIONES.includes(direction) ? direction : 'asc';
    else orden.direction = '';
    pagina.value = esId(texto('page')) ? Number(query.page) : 1;
  };

  // Filtros, busqueda y orden: lo que reciben la tabla, las metricas, Exportar y
  // los conteos de cada filtro (BAN-07).
  const parametros = () => {
    const params = {};
    Object.entries(filtros).forEach(([clave, valor]) => {
      if (estaActivo(valor)) params[clave] = valor;
    });
    if (orden.sort) {
      params.sort = orden.sort;
      params.direction = orden.direction;
    }
    return params;
  };

  // Lo que pide la tabla: la vista mas la pagina.
  const consulta = () => ({ ...parametros(), page: pagina.value });

  // La vista como query de la URL: todo en texto y la pagina solo si no es la 1.
  const query = () => {
    const resultado = Object.fromEntries(
      Object.entries(parametros()).map(([clave, valor]) => [
        clave,
        comoTexto(valor),
      ])
    );
    if (pagina.value > 1) resultado.page = String(pagina.value);
    return resultado;
  };

  // replace, no push: la bandeja no llena el historial del navegador.
  const guardarEnUrl = () => {
    if (mismaQuery(query(), route.query)) return;
    router.replace({ query: query() });
  };

  const aplicar = () => {
    guardarEnUrl();
    alCambiar(consulta());
  };

  // Se lee la URL antes de la primera carga y antes de vigilar los filtros.
  restaurar(route.query);

  // Al restaurar desde la URL los vigilantes no deben volver a la pagina 1.
  let restaurando = false;

  const volverAlInicio = () => {
    if (restaurando) return;
    pagina.value = 1;
    aplicar();
  };

  watch(() => INMEDIATAS.map(clave => filtros[clave]), volverAlInicio, {
    deep: true,
  });

  let esperaTexto = null;
  watch(
    () => CON_ESPERA.map(clave => filtros[clave]),
    () => {
      if (restaurando) return;
      clearTimeout(esperaTexto);
      esperaTexto = setTimeout(volverAlInicio, ESPERA_TEXTO_MS);
    }
  );
  onBeforeUnmount(() => clearTimeout(esperaTexto));

  // La URL de la bandeja cambia por fuera (el enlace de la barra lateral,
  // «Limpiar todo»): la vista la sigue. Los cambios propios ya coinciden y no
  // hacen nada; al salir a otra pantalla tampoco se toca nada.
  const restaurarYCargar = nueva => {
    clearTimeout(esperaTexto);
    restaurando = true;
    restaurar(nueva);
    // Los vigilantes de los filtros corren antes que este callback.
    Promise.resolve().then(() => {
      restaurando = false;
    });
    guardarEnUrl();
    alCambiar(consulta());
  };

  const rutaBandeja = route.name;
  watch(
    () => route.query,
    nueva => {
      if (route.name !== rutaBandeja || mismaQuery(query(), nueva)) return;
      restaurarYCargar(nueva);
    }
  );

  // Elegir un orden vuelve a la primera pagina (la 7 de otro orden no significa
  // nada). Sin direccion = el orden por defecto.
  const ordenarPor = (columna, direccion) => {
    orden.sort = direccion ? columna : '';
    orden.direction = direccion || '';
    pagina.value = 1;
    aplicar();
  };

  const irAPagina = destino => {
    pagina.value = destino;
    aplicar();
  };

  // Deja la bandeja como al entrar sin parametros, y la URL tambien (BAN-09).
  const limpiarTodo = () => restaurarYCargar({});

  // Un id bien escrito que no esta en su lista (catalogo o agentes) se descarta
  // cuando la lista ya cargo.
  const descartarSinOpcion = (clave, valores) => {
    if (filtros[clave] === '' || !valores.length) return;
    if (!valores.some(valor => String(valor) === String(filtros[clave])))
      filtros[clave] = '';
  };

  return {
    filtros,
    orden,
    pagina,
    parametros,
    consulta,
    query,
    guardarEnUrl,
    ordenarPor,
    irAPagina,
    limpiarTodo,
    descartarSinOpcion,
  };
}
