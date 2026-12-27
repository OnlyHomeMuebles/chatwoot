import {
  agrupar,
  autonomiaDe,
  controlDe,
  esVerdadero,
  problemaDe,
  unidadVisible,
} from '../configuracion';

// Las 33 claves de Helic3::Catalogo::SeederService::PARAMETROS, con su unidad.
const SEMBRADOS = {
  plazo_respuesta_pqr: 'dias_habiles',
  plazo_total_garantia: 'dias_habiles',
  meta_interna_garantia: 'dias',
  plazo_retracto: 'dias_habiles',
  amparo_garantia: 'meses',
  minimo_visitas_ruta: 'cantidad',
  umbral_confianza_agente: 'porcentaje',
  exigir_direccion_confirmada: 'booleano',
  mostrar_solo_ticket_garantia: 'booleano',
  erp_cache_horas: 'cantidad',
  erp_meses_compras: 'meses',
  ventana_doble_radicacion_minutos: 'cantidad',
  agentes_desde_bd: 'booleano',
  umbral_verde_garantia: 'dias_habiles',
  umbral_amarillo_garantia: 'dias_habiles',
  umbral_verde_pqr: 'dias_habiles',
  umbral_amarillo_pqr: 'dias_habiles',
  autonomia_radicar_pqr: 'texto',
  autonomia_resolver_pqr: 'texto',
  mensaje_bienvenida: 'texto',
  aviso_datos_personales: 'texto',
  enlace_politica_datos: 'texto',
  mensaje_solicitud_datos: 'texto',
  mensaje_visita_tecnica: 'texto',
  mensaje_recoleccion: 'texto',
  mensaje_cambio_producto: 'texto',
  correo_retracto: 'texto',
  correo_remitente: 'texto',
  bandeja_correo: 'texto',
  correos_cliente_activos: 'booleano',
  correo_firma: 'texto',
  correo_sitio_web: 'texto',
  producto_sin_registro: 'texto',
};
const parametros = Object.entries(SEMBRADOS).map(([clave, unidad], id) => ({
  id,
  clave,
  unidad,
}));
const conControl = control =>
  parametros.filter(p => controlDe(p) === control).map(p => p.clave);

describe('configuracion de parametros (ADM-06)', () => {
  it('las 33 claves quedan en un grupo, sin repetirse ni caer en Otros', () => {
    const grupos = agrupar(parametros);
    const claves = grupos.flatMap(g => g.items.map(p => p.clave));
    expect(grupos.map(g => [g.id, g.items.length])).toEqual([
      ['OPERACION', 4],
      ['AUTONOMIA', 5],
      ['COMUNICACION', 6],
      ['PLAZOS', 4],
      ['ALERTAS', 4],
      ['MENSAJES', 7],
      ['COMPRAS', 3],
    ]);
    expect(claves).toHaveLength(33);
    expect([...claves].sort()).toEqual(Object.keys(SEMBRADOS).sort());
  });

  it('una clave desconocida cae en Otros parámetros', () => {
    const logo = { id: 99, clave: 'correo_logo_url', unidad: 'texto' };
    const otros = agrupar([...parametros, logo]).at(-1);
    expect(otros.id).toBe('OTROS');
    expect(otros.items).toEqual([logo]);
    expect(controlDe(logo)).toBe('texto');
  });

  it('cada parámetro usa el control de su tipo', () => {
    expect(conControl('interruptor')).toHaveLength(4);
    expect(conControl('numero')).toHaveLength(14);
    expect(conControl('autonomia')).toEqual([
      'autonomia_radicar_pqr',
      'autonomia_resolver_pqr',
    ]);
    expect(conControl('area')).toHaveLength(7);
    expect(conControl('texto')).toHaveLength(6);
  });

  it('«cantidad» dice de qué es según la clave', () => {
    const unidad = clave =>
      unidadVisible(parametros.find(p => p.clave === clave));
    expect(unidad('minimo_visitas_ruta')).toBe('visitas');
    expect(unidad('erp_cache_horas')).toBe('horas');
    expect(unidad('ventana_doble_radicacion_minutos')).toBe('minutos');
    expect(unidad('plazo_retracto')).toBe('dias_habiles');
    expect(unidadVisible({ clave: 'otra', unidad: 'cantidad' })).toBe('');
  });

  it('lee Sí/No y autonomía como el servidor', () => {
    expect(['true', '1', 'TRUE'].every(esVerdadero)).toBe(true);
    expect(['false', '0', 'off'].some(esVerdadero)).toBe(false);
    expect(autonomiaDe('ejecuta')).toBe('ejecuta');
    expect(autonomiaDe('Ejecuta ')).toBe('propone');
  });

  it.each([
    ['dias_habiles', '0', ''],
    ['dias_habiles', '15', ''],
    ['dias_habiles', '2.5', 'ENTERO'],
    ['dias_habiles', '-1', 'ENTERO'],
    ['dias_habiles', '015', 'ENTERO'], // Integer('015') en Ruby es octal
    ['dias_habiles', 'quince', 'ENTERO'],
    ['dias_habiles', '  ', 'VACIO'],
    ['porcentaje', '100', ''],
    ['porcentaje', '101', 'PORCENTAJE'],
    ['texto', 'Hola 💙\nadiós', ''],
    ['texto', '', 'VACIO'],
  ])('valida %s «%s»', (unidad, valor, problema) => {
    expect(problemaDe({ clave: 'x', unidad }, valor)).toBe(problema);
  });
});
