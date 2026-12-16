/* global axios */
import ApiClient from './ApiClient';

class TicketsAPI extends ApiClient {
  constructor() {
    super('helic3/tickets', { accountScoped: true });
  }

  assign(ticketId, assigneeId) {
    return axios.post(`${this.url}/${ticketId}/assign`, {
      assignee_id: assigneeId,
    });
  }

  // Registra el resultado de la PQR (RES-01): la unica puerta para resolver, que
  // detiene el reloj legal. Endpoint propio, no un update de campos sueltos.
  //
  // Si el resultado abre garantia (GAR-05), el operador manda tambien el bloque
  // garantia { cobertura_ciudad_id, items: [...] }; es el MISMO endpoint, con un
  // parametro adicional. Sin garantia se omite y resuelve como siempre.
  resolver(ticketId, resultadoId, garantia = null) {
    const payload = { resultado_id: resultadoId };
    if (garantia) payload.garantia = garantia;
    return axios.post(`${this.url}/${ticketId}/resolucion`, payload);
  }

  // Registra/corrige los datos de la ficha del caso (DAT-01). Lo que el operador
  // manda aqui queda con fuente 'humano': la mas alta, no la pisa ni la IA ni el
  // ERP. La regla de precedencia la aplica el backend.
  registrarDatos(ticketId, datos) {
    return axios.patch(`${this.url}/${ticketId}/datos`, { datos });
  }

  // Registra una actividad de seguimiento (ACT-01). El autor y la fecha los pone
  // el servidor; responde el expediente.
  crearActividad(ticketId, actividad) {
    return axios.post(`${this.url}/${ticketId}/actividades`, { actividad });
  }

  // Avanza un producto de la garantia de proceso (GAR-03). El radicado cierra
  // solo cuando todos los productos resuelven; eso lo decide el backend.
  // GAR-08: cuando el movimiento cierra, observacion es obligatoria (el backend
  // responde 422 si falta); en los demas movimientos va vacia y se ignora.
  avanzarGarantia(garantiaId, itemId, procesoId, observacion = null) {
    const base = this.url.replace(/tickets$/, 'garantias');
    return axios.patch(`${base}/${garantiaId}/items/${itemId}`, {
      proceso_id: procesoId,
      observacion,
    });
  }

  // GAR-08: anexa o corrige la observacion de una garantia YA cerrada (figura 3:
  // cerradas antes del despliegue; figura 2: editar). Texto obligatorio.
  agregarObservacionCierre(garantiaId, observacion) {
    const base = this.url.replace(/tickets$/, 'garantias');
    return axios.patch(`${base}/${garantiaId}/observacion`, { observacion });
  }

  // Catalogos de clasificacion (API-01) para poblar los selectores del panel.
  // Cuelgan del mismo namespace helic3, al lado de tickets.
  catalogos() {
    return axios.get(this.url.replace(/tickets$/, 'catalogos'));
  }

  // CIU-04: catalogo DANE (departamentos + municipios activos) para el selector de
  // ciudad del wizard. Endpoint propio (no va en /catalogos) por ser una lista grande.
  municipios() {
    return axios.get(this.url.replace(/tickets$/, 'municipios'));
  }

  // ERP-08/11: consulta un cliente por cedula para autocompletar el wizard de PQR
  // manual. Acepta un AbortSignal para que una consulta nueva cancele la anterior
  // (useAbortableRequest). Cuelga del mismo namespace helic3.
  // En una sola consulta trae el cliente y sus facturas+productos (ERP-08/15). refrescar:
  // true manda ?refrescar=1 para saltar el cache (ERP-14, "Volver a consultar").
  consultarErpCliente(cedula, signal, { refrescar = false } = {}) {
    const base = this.url.replace(/tickets$/, 'erp/clientes');
    const params = refrescar ? { refrescar: 1 } : {};
    return axios.get(`${base}/${encodeURIComponent(cedula)}`, {
      signal,
      params,
    });
  }

  // Archivo documental del expediente (EVI-02/EVI-03): evidencias del cliente
  // (referenciadas, no copiadas) y cargas manuales del operador.
  documentos(ticketId) {
    return axios.get(`${this.url}/${ticketId}/documentos`);
  }

  // Carga manual (EVI-03, 7.2): multipart, no JSON -- FormData con el archivo
  // y la nota opcional. El backend fija clase evidencia, origen operador y el
  // usuario autenticado como remitente.
  subirDocumento(ticketId, formData) {
    return axios.post(`${this.url}/${ticketId}/documentos`, formData, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }
}

export default new TicketsAPI();
