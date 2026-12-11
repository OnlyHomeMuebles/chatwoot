// IND-21: formato de los valores de las gráficas (tooltip y etiqueta de cada
// barra): 'numero' 1.234 · 'porcentaje' 5,68% · 'moneda' $33.839.147.713.
const DECIMALES = { numero: 0, porcentaje: 2, moneda: 0 };

export const formatearValor = (valor, formato = 'numero', locale = 'es') => {
  const numero = new Intl.NumberFormat((locale || 'es').replace('_', '-'), {
    maximumFractionDigits: DECIMALES[formato],
  }).format(valor || 0);
  if (formato === 'porcentaje') return `${numero}%`;
  if (formato === 'moneda') return `$${numero}`;
  return numero;
};

// IND-21: tope "redondo" del eje para que las marcas no se repitan (con un
// máximo de 2 y 4 pasos, Math.round daba 0, 1, 1, 2, 2). El paso sale de la
// serie 1-1,5-2-2,5-3-4-5-6-8-10 por potencia de 10; en conteos (entero) el
// paso tiene que ser un número entero.
const PASOS_AGRADABLES = [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10];

export const topeDeEje = (maximo, pasos, { entero = true } = {}) => {
  const crudo = Math.max(maximo, 0) / pasos;
  if (!crudo) return pasos;
  const magnitud = 10 ** Math.floor(Math.log10(crudo));
  const paso = PASOS_AGRADABLES.map(base => base * magnitud).find(
    candidato => candidato >= crudo && (!entero || Number.isInteger(candidato))
  );
  return paso * pasos;
};
