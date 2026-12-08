// COR-07: a que evento responde una plantilla de correo. Solo los disparadores
// que de verdad envia Helic3::Correos::NotificarCliente (dev): un producto pasa
// a un proceso de garantia, o se cierra el caso ("Finalizamos tu PQR": PQR
// finalizada sin garantia o garantia finalizada). En el selector cada uno es un
// valor plano: 'cierre_caso' y 'proceso:<id>'.
const CIERRE = 'cierre_caso';

export const valorDe = plantilla =>
  plantilla.disparador === 'proceso_garantia'
    ? `proceso:${plantilla.proceso_garantia_id}`
    : plantilla.disparador;

// lo que se manda al servidor para un valor del selector.
export const atributosDe = valor => {
  const [tipo, id] = valor.split(':');
  if (tipo === 'proceso') {
    return { disparador: 'proceso_garantia', proceso_garantia_id: Number(id) };
  }
  return { disparador: valor, proceso_garantia_id: null };
};

export const etiquetaDe = (t, plantilla) =>
  plantilla.disparador === 'proceso_garantia'
    ? t('TICKETS.CORREOS.DISPARADOR_PROCESO', {
        proceso: plantilla.proceso_nombre,
      })
    : t('TICKETS.CORREOS.DISPARADOR_CIERRE');

export const ayudaDe = (t, valor) =>
  atributosDe(valor).disparador === CIERRE
    ? t('TICKETS.CORREOS.DISPARADOR_CIERRE_AYUDA')
    : t('TICKETS.CORREOS.DISPARADOR_PROCESO_AYUDA');

// grupo para el Select de Nogal. Un disparador ya usado por otra plantilla
// (distinta de `actual`) sale deshabilitado: dos correos para el mismo evento
// serian ambiguos (el servidor tambien lo rechaza con un 422).
export const gruposDisparador = ({ t, procesos, usados, actual }) => {
  const opcion = (value, label) => ({
    value,
    label,
    disabled: value !== actual && usados.has(value),
  });
  return [
    {
      label: t('TICKETS.CORREOS.GRUPO_GARANTIA'),
      options: procesos.map(p =>
        opcion(
          `proceso:${p.id}`,
          t('TICKETS.CORREOS.DISPARADOR_PROCESO', { proceso: p.nombre })
        )
      ),
    },
    {
      label: t('TICKETS.CORREOS.GRUPO_CIERRE'),
      options: [opcion(CIERRE, t('TICKETS.CORREOS.DISPARADOR_CIERRE'))],
    },
  ];
};
