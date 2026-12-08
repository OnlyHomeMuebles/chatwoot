import {
  valorDe,
  atributosDe,
  etiquetaDe,
  ayudaDe,
  gruposDisparador,
} from '../disparadores';

const t = (clave, args) =>
  args ? `${clave}:${Object.values(args)[0]}` : clave;

describe('disparadores de correo', () => {
  it('valorDe y atributosDe son inversos', () => {
    const casos = [
      { disparador: 'proceso_garantia', proceso_garantia_id: 3 },
      { disparador: 'cierre_caso', proceso_garantia_id: null },
    ];
    casos.forEach(caso => expect(atributosDe(valorDe(caso))).toEqual(caso));
  });

  it('etiquetaDe nombra el proceso o el cierre del caso', () => {
    expect(
      etiquetaDe(t, {
        disparador: 'proceso_garantia',
        proceso_nombre: 'Visita técnica',
      })
    ).toBe('TICKETS.CORREOS.DISPARADOR_PROCESO:Visita técnica');
    expect(etiquetaDe(t, { disparador: 'cierre_caso' })).toBe(
      'TICKETS.CORREOS.DISPARADOR_CIERRE'
    );
  });

  it('ayudaDe explica cuando sale cada uno', () => {
    expect(ayudaDe(t, 'cierre_caso')).toBe(
      'TICKETS.CORREOS.DISPARADOR_CIERRE_AYUDA'
    );
    expect(ayudaDe(t, 'proceso:4')).toBe(
      'TICKETS.CORREOS.DISPARADOR_PROCESO_AYUDA'
    );
  });

  it('solo ofrece lo que dev envia: procesos de garantia y cierre del caso', () => {
    const grupos = gruposDisparador({
      t,
      procesos: [{ id: 5, nombre: 'Visita' }],
      usados: new Set(),
      actual: null,
    });
    expect(grupos.flatMap(g => g.options.map(o => o.value))).toEqual([
      'proceso:5',
      'cierre_caso',
    ]);
  });

  it('deshabilita lo usado por otra plantilla, pero no el disparador actual', () => {
    const grupos = gruposDisparador({
      t,
      procesos: [
        { id: 5, nombre: 'Visita' },
        { id: 6, nombre: 'Recolección' },
      ],
      usados: new Set(['proceso:5', 'cierre_caso']),
      actual: 'proceso:5',
    });
    const opciones = grupos.flatMap(g => g.options);
    expect(opciones.find(o => o.value === 'proceso:5').disabled).toBe(false);
    expect(opciones.find(o => o.value === 'proceso:6').disabled).toBe(false);
    expect(opciones.find(o => o.value === 'cierre_caso').disabled).toBe(true);
  });
});
