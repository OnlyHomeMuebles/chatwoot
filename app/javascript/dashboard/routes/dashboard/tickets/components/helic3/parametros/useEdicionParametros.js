import { computed, onBeforeUnmount, onMounted, reactive } from 'vue';
import { onBeforeRouteLeave } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import { causaDelError } from '../catalogos/configuracion';

// Edicion conjunta de los parametros (ADM-06). Vive en la pagina y no en el panel
// para que lo escrito sobreviva al cambio de seccion.
export const useEdicionParametros = () => {
  const store = useStore();
  const { t } = useI18n();

  const ediciones = reactive({}); // id -> valor sin guardar
  const causas = reactive({}); // id -> por que lo rechazo el servidor
  const pendientes = computed(() => Object.keys(ediciones).length);

  const editar = (parametro, valor) => {
    delete causas[parametro.id];
    if (valor === parametro.valor) delete ediciones[parametro.id];
    else ediciones[parametro.id] = valor;
  };

  const cancelar = () => {
    [ediciones, causas].forEach(mapa =>
      Object.keys(mapa).forEach(id => delete mapa[id])
    );
  };

  const guardar = async () => {
    const cambios = Object.entries(ediciones).map(([id, valor]) => ({
      id: Number(id),
      valor,
    }));
    try {
      const rechazados = await store.dispatch(
        'pqrCatalogos/updateParametros',
        cambios
      );
      const errores = new Map(rechazados.map(r => [r.id, r.error]));
      cambios.forEach(({ id, valor }) => {
        if (errores.has(id)) causas[id] = causaDelError(errores.get(id), t);
        // si se volvio a escribir mientras guardaba, eso sigue pendiente
        else if (ediciones[id] === valor) delete ediciones[id];
      });
      useAlert(
        errores.size
          ? t('TICKETS.ADMIN.PARAMS.PARTIAL', { n: errores.size })
          : t('TICKETS.ADMIN.SAVED')
      );
    } catch (error) {
      useAlert(causaDelError(error, t));
    }
  };

  onBeforeRouteLeave(
    () =>
      !pendientes.value ||
      // eslint-disable-next-line no-alert
      window.confirm(t('TICKETS.ADMIN.PARAMS.LEAVE_CONFIRM'))
  );
  const alSalirVentana = e => {
    if (pendientes.value) {
      e.preventDefault();
      e.returnValue = '';
    }
  };
  onMounted(() => window.addEventListener('beforeunload', alSalirVentana));
  onBeforeUnmount(() =>
    window.removeEventListener('beforeunload', alSalirVentana)
  );

  return { ediciones, causas, pendientes, editar, cancelar, guardar };
};
