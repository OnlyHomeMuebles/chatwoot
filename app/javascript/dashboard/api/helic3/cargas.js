/* global axios */
import ApiClient from '../ApiClient';

// IND-03 (parcial): "Carga de Datos". IND-27: facturas y devoluciones; las
// devoluciones llevan el año (el Excel no lo trae).
class CargasAPI extends ApiClient {
  constructor() {
    super('helic3/cargas', { accountScoped: true });
  }

  subir({ tipo, modo, archivo, anio }) {
    const datos = new FormData();
    datos.append('tipo', tipo);
    datos.append('modo', modo);
    datos.append('archivo', archivo);
    if (anio) datos.append('anio', anio);
    return axios.post(this.url, datos);
  }

  // IND-20: registros, columnas faltantes y cabecera, sin guardar nada.
  validar({ tipo, archivo }) {
    const datos = new FormData();
    datos.append('tipo', tipo);
    datos.append('archivo', archivo);
    return axios.post(`${this.url}/validar`, datos);
  }
}

export default new CargasAPI();
