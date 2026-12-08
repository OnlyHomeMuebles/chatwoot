import { onBeforeUnmount, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';

// BAN-08: estado de la Bandeja de PQR (filtros, busqueda, orden y pagina) con la
// URL como unica fuente. Los nombres de la query son los mismos del endpoint
// (GET helic3/pqr) y de Exportar; la pagina va como `page`. La pestaña no tiene
// parametro propio: se deduce de sin_responder y etapa_id.

const esId = valor => /^[1-9]\d*$/.test(valor);
const esVerdadero = valor => valor === 'true';
const unoDe = lista => valor => lista.includes(valor);

export const ESTADOS_GARANTIA = ['en_proceso', 'finalizada', 'sin_garantia'];
export const COLUMNAS_ORDENABLES = [
  'cliente',
  'radicado',
  'motivo',
  'etapa',
  'garantia',
  'vencimiento',
  'responsable',
];
const DIRECCIONES = ['asc', 'desc'];
const ESPERA_BUSQUEDA_MS = 300;

// Valor vacio y validador de cada filtro. Un valor que no pasa se descarta.
const FILTROS = {
  categoria_id: { vacio: '', valido: esId },
  tipo_id: { vacio: '', valido: esId },
  etapa_id: { vacio: '', valido: esId },
  assignee_id: { vacio: '', valido: esId },
  q: { vacio: '', valido: valor => valor.trim() !== '' },
  vencidas: { vacio: false, valido: esVerdadero },
  sin_responder: { vacio: false, valido: esVerdadero },
  garantia_estado: { vacio: '', valido: unoDe(ESTADOS_GARANTIA) },
  garantia_proceso_id: { vacio: '', valido: esId },
};

const filtrosVacios = () =>
  Object.fromEntries(
    Object.entries(FILTROS).map(([clave, { vacio }]) => [clave, vacio])
  );

const mismaQuery = (a, b) => {
  const claves = Object.keys(a);
  return (
    claves.length === Object.keys(b).length &&
    claves.every(clave => b[clave] === a[clave])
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

  // Filtros, busqueda y orden: lo que reciben la tabla, las metricas y Exportar.
  const parametros = () => {
    const params = {};
    Object.entries(filtros).forEach(([clave, valor]) => {
      if (valor !== '' && valor !== false) params[clave] = valor;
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
        String(valor),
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

  const clavesInmediatas = Object.keys(FILTROS).filter(clave => clave !== 'q');
  watch(() => clavesInmediatas.map(clave => filtros[clave]), volverAlInicio);

  let esperaBusqueda = null;
  watch(
    () => filtros.q,
    () => {
      if (restaurando) return;
      clearTimeout(esperaBusqueda);
      esperaBusqueda = setTimeout(volverAlInicio, ESPERA_BUSQUEDA_MS);
    }
  );
  onBeforeUnmount(() => clearTimeout(esperaBusqueda));

  // La URL de la bandeja cambia por fuera (el enlace de la barra lateral): la
  // vista la sigue. Los cambios propios ya coinciden y no hacen nada; al salir a
  // otra pantalla tampoco se toca nada.
  const rutaBandeja = route.name;
  watch(
    () => route.query,
    nueva => {
      if (route.name !== rutaBandeja || mismaQuery(query(), nueva)) return;
      clearTimeout(esperaBusqueda);
      restaurando = true;
      restaurar(nueva);
      // Los vigilantes de los filtros corren antes que este callback.
      Promise.resolve().then(() => {
        restaurando = false;
      });
      alCambiar(consulta());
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
    descartarSinOpcion,
  };
}
