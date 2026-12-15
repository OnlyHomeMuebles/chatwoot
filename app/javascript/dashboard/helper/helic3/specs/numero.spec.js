import { formatearValor, topeDeEje } from '../numero';

describe('helper/helic3/numero (IND-21)', () => {
  it('formatea número, porcentaje y moneda', () => {
    expect(formatearValor(35574, 'numero', 'es')).toBe('35.574');
    expect(formatearValor(5.678, 'porcentaje', 'es')).toBe('5,68%');
    expect(formatearValor(33839147713, 'moneda', 'es')).toBe('$33.839.147.713');
  });

  it('da un tope de eje con pasos enteros y sin marcas repetidas en conteos', () => {
    expect(topeDeEje(2, 4)).toBe(4);
    expect(topeDeEje(6, 4)).toBe(8);
    expect(topeDeEje(2392, 4)).toBe(2400);
    expect(topeDeEje(0, 4)).toBe(4);
  });

  it('admite pasos con decimales cuando no es un conteo', () => {
    expect(topeDeEje(7.25, 4, { entero: false })).toBe(8);
    expect(topeDeEje(0.5, 4, { entero: false })).toBeCloseTo(0.6);
  });
});
