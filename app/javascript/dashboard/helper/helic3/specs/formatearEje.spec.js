import { formatearEje } from '../numero';

// IND-28: el eje de una gráfica en pesos va en cifras cortas.
describe('formatearEje', () => {
  // Intl separa con un espacio no separable: se normaliza para comparar.
  const corta = valor =>
    formatearEje(valor, 'moneda', 'es').replace(/\s/g, ' ');

  it('en pesos usa la cifra corta', () => {
    expect(corta(1500000)).toBe('$1,5 M');
    expect(corta(20000)).toBe('$20 mil');
  });

  it('los demás formatos quedan como formatearValor', () => {
    expect(formatearEje(1234, 'numero', 'es')).toBe('1234');
    expect(formatearEje(5.5, 'porcentaje', 'es')).toBe('5,5%');
  });
});
