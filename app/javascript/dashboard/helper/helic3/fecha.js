// dd/mm/aaaa desde una fecha ISO ('YYYY-MM-DD'), sin pasar por Date (evita
// corrimientos de zona horaria). GAR-09: el aviso de vigencia y la fila "Fecha de
// compra" comparten este formato.
export const fechaDMY = iso =>
  iso ? iso.slice(0, 10).split('-').reverse().join('/') : '';

// IND-21: meses por nombre ("Enero") y trimestres "T1 (Ene–Mar)", como el
// Dash CX. Nunca "2026-01" ni "2026-T1" en pantalla. Intl con el idioma de la
// cuenta, igual que el selector de mes; el año y el día de la fecha de
// referencia no importan, solo se lee el mes.
const localeIntl = locale => (locale || 'es').replace('_', '-');

const capitalizar = texto => texto.charAt(0).toUpperCase() + texto.slice(1);

export const nombreMes = (mes, locale) =>
  capitalizar(
    new Intl.DateTimeFormat(localeIntl(locale), { month: 'long' }).format(
      new Date(2026, mes - 1, 1)
    )
  );

// Tres letras, como el Dash CX ("Sep", no el "sept." de Intl en español).
const mesCorto = (mes, locale) => nombreMes(mes, locale).slice(0, 3);

// 'YYYY-MM' -> "Enero" ("Enero 2026" si la vista mezcla años).
export const etiquetaMes = (periodo, locale, conAnio = false) => {
  const [anio, mes] = periodo.split('-');
  const nombre = nombreMes(Number(mes), locale);
  return conAnio ? `${nombre} ${anio}` : nombre;
};

// 'YYYY-Tn' o 'Tn' -> "T1 (Ene–Mar)" ("T1 (Ene–Mar) 2026" si la vista mezcla años).
export const etiquetaTrimestre = (periodo, locale, conAnio = false) => {
  const [anio, numero] = periodo.includes('-T')
    ? periodo.split('-T')
    : [null, periodo.slice(1)];
  const primerMes = (Number(numero) - 1) * 3 + 1;
  const desde = mesCorto(primerMes, locale);
  const hasta = mesCorto(primerMes + 2, locale);
  const etiqueta = `T${numero} (${desde}–${hasta})`;
  return conAnio && anio ? `${etiqueta} ${anio}` : etiqueta;
};

// "Última actualización": fecha y hora en el idioma de la cuenta.
export const fechaHora = (fecha, locale) =>
  new Intl.DateTimeFormat(localeIntl(locale), {
    dateStyle: 'short',
    timeStyle: 'short',
  }).format(fecha);
