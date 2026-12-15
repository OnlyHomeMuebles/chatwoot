// IND-25/26: matriz "motivo/detalle x trimestre" del Dash CX, compartida por
// Garantías y Derechos de Petición. Sale como columnas + filas + Total para
// TablaIndicador y como categorías + series para la gráfica; las dos vistas
// comparten los mismos números. Solo los trimestres con datos, celdas en 0
// vacías, orden por total; con un trimestre abierto, sus meses.
export const TRIMESTRES = ['T1', 'T2', 'T3', 'T4'];
const TRIMESTRES_NUMERO = { T1: 1, T2: 2, T3: 3, T4: 4 };

export const trimestreDeMes = periodo =>
  Math.floor((Number(periodo.split('-')[1]) - 1) / 3) + 1;

// Pivotea {campo, periodo, cantidad} (lo que trae *_por_mes) a series por
// nombre, recortadas al trimestre abierto.
const pivotPorMes = (filas, campo, trimestre, etiquetaSinDato) => {
  const delTrimestre = filas.filter(
    fila => TRIMESTRES_NUMERO[trimestre] === trimestreDeMes(fila.periodo)
  );
  const categorias = [
    ...new Set(delTrimestre.map(fila => fila.periodo)),
  ].sort();
  const nombres = [
    ...new Set(delTrimestre.map(fila => fila[campo] ?? etiquetaSinDato)),
  ];
  const series = nombres.map(nombre => ({
    nombre,
    valores: categorias.map(
      periodo =>
        delTrimestre.find(
          fila =>
            (fila[campo] ?? etiquetaSinDato) === nombre &&
            fila.periodo === periodo
        )?.cantidad || 0
    ),
  }));
  return { categorias, series };
};

const sumar = (filas, campo) =>
  filas.reduce((suma, fila) => suma + (fila[campo] || 0), 0);

// `idDe(nombre)` da el id del catálogo para filtrar desde la tabla o la
// gráfica; la fila "sin dato" no tiene id y no filtra.
export const armarMatriz = ({
  filasTrimestre,
  filasMes,
  campo,
  seleccionado,
  etiquetaSinDato,
  etiquetaColumna,
  etiquetaTotal,
  etiquetarMes,
  etiquetarTrimestre,
  idDe,
}) => {
  const pivot = seleccionado
    ? pivotPorMes(filasMes, campo, seleccionado, etiquetaSinDato)
    : null;
  const series =
    pivot?.series ??
    filasTrimestre.map(fila => ({
      nombre: fila[campo] ?? etiquetaSinDato,
      valores: [fila.t1, fila.t2, fila.t3, fila.t4],
    }));
  const categorias =
    pivot?.categorias ??
    TRIMESTRES.filter((_, indice) =>
      series.some(serie => serie.valores[indice] > 0)
    );
  const valoresDe = serie =>
    pivot
      ? serie.valores
      : categorias.map(
          categoria => serie.valores[TRIMESTRES_NUMERO[categoria] - 1]
        );
  const etiquetasCategoria = categorias.map(categoria =>
    pivot ? etiquetarMes(categoria) : etiquetarTrimestre(categoria)
  );
  const columnas = [
    { clave: 'nombre', etiqueta: etiquetaColumna },
    ...categorias.map((categoria, indice) => ({
      clave: categoria,
      etiqueta: etiquetasCategoria[indice],
      numerica: true,
      vacioSiCero: true,
    })),
    {
      clave: 'total',
      etiqueta: etiquetaTotal,
      numerica: true,
      clase: 'font-medium text-n-slate-12',
    },
  ];
  const filas = series
    .map(serie => {
      const valores = valoresDe(serie);
      return {
        nombre: serie.nombre,
        valor: serie.nombre === etiquetaSinDato ? null : idDe(serie.nombre),
        ...Object.fromEntries(
          categorias.map((categoria, indice) => [categoria, valores[indice]])
        ),
        total: valores.reduce((suma, valor) => suma + (valor || 0), 0),
      };
    })
    .sort((a, b) => b.total - a.total);
  return {
    columnas,
    filas,
    total: {
      nombre: etiquetaTotal,
      ...Object.fromEntries(
        [...categorias, 'total'].map(clave => [clave, sumar(filas, clave)])
      ),
    },
    categorias,
    etiquetasCategoria,
    series: filas.map(fila => ({
      nombre: fila.nombre,
      valores: categorias.map(categoria => fila[categoria]),
    })),
  };
};
