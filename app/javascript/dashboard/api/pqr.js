/* global axios */
import ApiClient from './ApiClient';

// Cliente propio de la bandeja de PQR (BAN-01): pega contra GET helic3/pqr, el
// indice paginado y filtrado en servidor. Separado del cliente del panel de
// conversacion (api/tickets.js) a proposito: son dos consumidores distintos.
class PqrInboxAPI extends ApiClient {
  constructor() {
    super('helic3/pqr', { accountScoped: true });
  }

  // params: los filtros de Helic3::Bandeja::Filtros (BAN-05) mas sort, direction y page
  list(params = {}) {
    return axios.get(this.url, { params });
  }

  // Exportar (BAN-04): los mismos params de list, sin page, en CSV. responseType
  // 'blob' para que axios no intente parsear el cuerpo como JSON.
  exportar(params = {}) {
    return axios.get(`${this.url}/exportar`, { params, responseType: 'blob' });
  }

  // Opciones y conteos de cada filtro (BAN-07), con los mismos params de list.
  filtros(params = {}, { signal } = {}) {
    return axios.get(`${this.url}/filtros`, { params, signal });
  }

  // Cola de decisiones (DEC-01): lo que el agente propuso y espera a una persona.
  decisiones() {
    return axios.get(`${this.url}/decisiones`);
  }

  // Contadores del rail (VIS-05): dos numeros (sin_responder y decisiones
  // pendientes) con puras consultas COUNT, sin traer registros ni pisar la bandeja.
  contadores() {
    return axios.get(`${this.url}/contadores`);
  }

  // Aprobar = aplicar el resultado propuesto por la unica puerta de resolucion
  // (RES-01, de Samuel), que fija origen: humano. baseUrl() da el prefijo de la
  // cuenta, sin armar la ruta a mano con replace.
  aprobar(ticketId, resultadoId) {
    return axios.post(
      `${this.baseUrl()}/helic3/tickets/${ticketId}/resolucion`,
      {
        resultado_id: resultadoId,
      }
    );
  }
}

export default new PqrInboxAPI();
