/* global axios */
import ApiClient from '../ApiClient';

// IND-01/IND-02: cliente de la seccion "Indicadores" (lo que hoy se consulta
// en el Dash CX externo). Un metodo por pestaña.
class IndicadoresAPI extends ApiClient {
  constructor() {
    super('helic3/indicadores', { accountScoped: true });
  }

  garantias(params, { signal } = {}) {
    return axios.get(`${this.url}/garantias`, { params, signal });
  }

  // Detalle de clientes y casos (mockup v12): misma tabla de #garantias,
  // paginada aparte para no recalcular los agregados en cada pagina.
  garantiasCasos(params, { signal } = {}) {
    return axios.get(`${this.url}/garantias/casos`, { params, signal });
  }

  // IND-24: las garantias de un producto (modal "Detalle: {producto}").
  garantiasProducto(params, { signal } = {}) {
    return axios.get(`${this.url}/garantias/producto`, { params, signal });
  }

  pqr(params, { signal } = {}) {
    return axios.get(`${this.url}/pqr`, { params, signal });
  }

  todas(params, { signal } = {}) {
    return axios.get(`${this.url}/todas`, { params, signal });
  }

  devoluciones(params, { signal } = {}) {
    return axios.get(`${this.url}/devoluciones`, { params, signal });
  }

  // Detalle de clientes y casos (mismo patron de garantiasCasos).
  devolucionesCasos(params, { signal } = {}) {
    return axios.get(`${this.url}/devoluciones/casos`, { params, signal });
  }

  // IND-05: misma tabla, mismos filtros, en CSV. responseType: 'blob' para que
  // axios no intente parsear el cuerpo como JSON.
  garantiasCsv(seccion, params = {}) {
    return axios.get(`${this.url}/garantias/csv`, {
      params: { ...params, seccion },
      responseType: 'blob',
    });
  }

  pqrCsv(seccion, params = {}) {
    return axios.get(`${this.url}/pqr/csv`, {
      params: { ...params, seccion },
      responseType: 'blob',
    });
  }

  devolucionesCsv(seccion, params = {}) {
    return axios.get(`${this.url}/devoluciones/csv`, {
      params: { ...params, seccion },
      responseType: 'blob',
    });
  }
}

export default new IndicadoresAPI();
