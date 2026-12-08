import { ref } from 'vue';
import PqrInboxAPI from 'dashboard/api/pqr';
import { useAbortableRequest } from 'dashboard/composables/useAbortableRequest';

/**
 * BAN-07 en el frontend: opciones y conteos de cada filtro de la bandeja, con los
 * mismos parametros de la tabla. Solo vale la ultima peticion: si el usuario
 * cambia de filtro antes de que llegue la respuesta, la anterior se cancela.
 * Un error deja las opciones anteriores: los menus siguen sirviendo sin conteos.
 */
export function useOpcionesFiltros() {
  const opciones = ref({});
  const { run } = useAbortableRequest();

  const cargarOpciones = async params => {
    try {
      const data = await run(signal =>
        PqrInboxAPI.filtros(params, { signal }).then(r => r.data)
      );
      if (data) opciones.value = data;
    } catch {
      // sin conteos nuevos; la tabla ya avisa si el servidor falla
    }
  };

  // Conteo de una opcion, o null si aun no llego (el menu no muestra numero).
  const conteo = (clave, valor) => {
    const opcion = (opciones.value[clave] || []).find(
      o => String(o.value) === String(valor)
    );
    return opcion ? opcion.count : null;
  };

  return { opciones, cargarOpciones, conteo };
}
