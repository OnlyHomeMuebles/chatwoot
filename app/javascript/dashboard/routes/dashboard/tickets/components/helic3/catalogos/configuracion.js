// Configuracion de los catalogos editables (ADM-01, tabla y modal desde ADM-05).

// Catalogos cuyo registro es femenino: la etiqueta de estado concuerda (Activa).
const FEMENINOS = ['categorias', 'etapas_pqr', 'coberturas_ciudad'];
export const esFemenino = tipo => FEMENINOS.includes(tipo);

// Campos propios de cada catalogo, con el CONTROL resuelto por el tipo de columna
// (no por el nombre): abre_garantia es enum en motivos y booleano en resultados.
// El orden es el de las columnas de la tabla. `default` solo se declara cuando el
// default en blanco (false) no coincide con el de la columna: genera_radicado nace
// en true (ADM-02). `soloModal` deja el campo fuera de la tabla.
const ENUM_ABRE_GARANTIA = ['nunca', 'siempre', 'segun_analisis'];
export const CAMPOS = {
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
    { key: 'municipio_id', tipo: 'municipio', soloModal: true },
    { key: 'tecnico_propio', tipo: 'bool' },
    { key: 'origen_ruta', tipo: 'proceso' },
  ],
};

export const TIPOS = Object.keys(CAMPOS);

// El back responde el detalle en dos formas segun el caso: las validaciones del
// modelo (p.ej. un codigo mal formado, #127) viajan en data.message via
// render_record_invalid; "esta referenciado"/"tipo desconocido" van en data.error.
// Se leen ambos para que Karen vea POR QUE se rechazo, no un "Error" pelado.
export const causaDelError = (error, t) =>
  error?.response?.status === 401
    ? t('TICKETS.ADMIN.FORBIDDEN')
    : error?.response?.data?.message ||
      error?.response?.data?.error ||
      t('TICKETS.ADMIN.ERROR');
