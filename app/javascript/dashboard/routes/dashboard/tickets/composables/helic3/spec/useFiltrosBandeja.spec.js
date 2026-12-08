import { defineComponent, nextTick, reactive } from 'vue';
import { mount } from '@vue/test-utils';
import { useFiltrosBandeja } from '../useFiltrosBandeja';

const route = reactive({ name: 'tickets_index', query: {} });
const router = {
  replace: vi.fn(({ query }) => {
    route.query = query;
  }),
};

vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => router,
}));

const montar = (query = {}) => {
  route.name = 'tickets_index';
  route.query = query;
  const alCambiar = vi.fn();
  let bandeja;
  const wrapper = mount(
    defineComponent({
      setup() {
        bandeja = useFiltrosBandeja(alCambiar);
        return () => null;
      },
    })
  );
  return { bandeja, alCambiar, wrapper };
};

describe('useFiltrosBandeja — estado de la bandeja en la URL (BAN-08)', () => {
  beforeEach(() => {
    router.replace.mockClear();
  });

  it('restaura filtros, busqueda, orden y pagina de la URL sin recargar por su cuenta', async () => {
    const { bandeja, alCambiar } = montar({
      categoria_id: '3',
      q: 'perez',
      sin_responder: 'true',
      garantia_estado: 'en_proceso',
      sort: 'radicado',
      direction: 'desc',
      page: '4',
    });
    await nextTick();

    expect(bandeja.filtros).toMatchObject({
      categoria_id: '3',
      q: 'perez',
      sin_responder: true,
      garantia_estado: 'en_proceso',
      tipo_id: '',
    });
    expect(bandeja.orden).toEqual({ sort: 'radicado', direction: 'desc' });
    expect(bandeja.pagina.value).toBe(4);
    expect(bandeja.consulta()).toEqual({
      categoria_id: '3',
      q: 'perez',
      sin_responder: true,
      garantia_estado: 'en_proceso',
      sort: 'radicado',
      direction: 'desc',
      page: 4,
    });
    expect(alCambiar).not.toHaveBeenCalled();
    expect(router.replace).not.toHaveBeenCalled();
  });

  it('descarta los valores invalidos de la URL', () => {
    const { bandeja } = montar({
      categoria_id: 'abc',
      tipo_id: '0',
      etapa_id: ['1', '2'],
      garantia_estado: 'quizas',
      sin_responder: 'si',
      sort: 'no_existe',
      direction: 'desc',
      page: '-2',
      otro: 'x',
    });

    expect(bandeja.parametros()).toEqual({});
    expect(bandeja.pagina.value).toBe(1);
    bandeja.guardarEnUrl();
    expect(router.replace).toHaveBeenCalledWith({ query: {} });
  });

  it('una direccion invalida con una columna valida queda ascendente', () => {
    const { bandeja } = montar({ sort: 'cliente', direction: 'arriba' });

    expect(bandeja.orden).toEqual({ sort: 'cliente', direction: 'asc' });
  });

  it('cambiar un filtro vuelve a la pagina 1, reemplaza la URL y recarga', async () => {
    const { bandeja, alCambiar } = montar({ page: '3', tipo_id: '2' });

    bandeja.filtros.categoria_id = 7;
    await nextTick();

    expect(bandeja.pagina.value).toBe(1);
    expect(router.replace).toHaveBeenCalledWith({
      query: { categoria_id: '7', tipo_id: '2' },
    });
    expect(alCambiar).toHaveBeenCalledWith({
      categoria_id: 7,
      tipo_id: '2',
      page: 1,
    });
  });

  it('la busqueda espera 300 ms antes de tocar la URL y recargar', async () => {
    vi.useFakeTimers();
    const { bandeja, alCambiar } = montar();

    bandeja.filtros.q = 'ana';
    await nextTick();
    vi.advanceTimersByTime(299);
    expect(alCambiar).not.toHaveBeenCalled();

    vi.advanceTimersByTime(1);
    expect(router.replace).toHaveBeenCalledWith({ query: { q: 'ana' } });
    expect(alCambiar).toHaveBeenCalledTimes(1);
    vi.useRealTimers();
  });

  it('al salir de la bandeja cancela la busqueda pendiente', async () => {
    vi.useFakeTimers();
    const { bandeja, alCambiar, wrapper } = montar();

    bandeja.filtros.q = 'ana';
    await nextTick();
    wrapper.unmount();
    vi.advanceTimersByTime(300);

    expect(alCambiar).not.toHaveBeenCalled();
    expect(router.replace).not.toHaveBeenCalled();
    vi.useRealTimers();
  });

  it('ordenar vuelve a la pagina 1; paginar conserva filtros y orden', () => {
    const { bandeja, alCambiar } = montar({ page: '5', categoria_id: '1' });

    bandeja.ordenarPor('vencimiento', 'asc');
    expect(router.replace).toHaveBeenLastCalledWith({
      query: { categoria_id: '1', sort: 'vencimiento', direction: 'asc' },
    });

    bandeja.irAPagina(2);
    expect(router.replace).toHaveBeenLastCalledWith({
      query: {
        categoria_id: '1',
        sort: 'vencimiento',
        direction: 'asc',
        page: '2',
      },
    });
    expect(alCambiar).toHaveBeenLastCalledWith({
      categoria_id: '1',
      sort: 'vencimiento',
      direction: 'asc',
      page: 2,
    });

    bandeja.ordenarPor('vencimiento', '');
    expect(bandeja.orden).toEqual({ sort: '', direction: '' });
  });

  it('si la URL ya coincide no la vuelve a reemplazar', () => {
    const { bandeja } = montar({ categoria_id: '1', page: '2' });

    bandeja.guardarEnUrl();

    expect(router.replace).not.toHaveBeenCalled();
  });

  it('si la URL de la bandeja cambia por fuera, la sigue sin volver a la pagina 1', async () => {
    const { bandeja, alCambiar } = montar({ categoria_id: '1' });

    route.query = { tipo_id: '4', page: '3' };
    await nextTick();
    await nextTick();

    expect(bandeja.filtros.categoria_id).toBe('');
    expect(bandeja.filtros.tipo_id).toBe('4');
    expect(bandeja.pagina.value).toBe(3);
    expect(alCambiar).toHaveBeenCalledTimes(1);
    expect(alCambiar).toHaveBeenCalledWith({ tipo_id: '4', page: 3 });
    expect(router.replace).not.toHaveBeenCalled();
  });

  it('no toca nada cuando la ruta ya no es la bandeja', async () => {
    const { bandeja, alCambiar } = montar({ categoria_id: '1' });

    route.name = 'helic3_pqr_detail';
    route.query = {};
    await nextTick();

    expect(bandeja.filtros.categoria_id).toBe('1');
    expect(alCambiar).not.toHaveBeenCalled();
  });

  it('descarta un id que no esta en su lista, solo cuando la lista ya cargo', async () => {
    const { bandeja } = montar({ assignee_id: '99', categoria_id: '2' });

    bandeja.descartarSinOpcion('assignee_id', []);
    expect(bandeja.filtros.assignee_id).toBe('99');

    bandeja.descartarSinOpcion('assignee_id', [1, 2]);
    bandeja.descartarSinOpcion('categoria_id', [1, 2]);
    await nextTick();

    expect(bandeja.filtros.assignee_id).toBe('');
    expect(bandeja.filtros.categoria_id).toBe('2');
    expect(router.replace).toHaveBeenCalledWith({
      query: { categoria_id: '2' },
    });
  });

  describe('filtros nuevos (BAN-09)', () => {
    it('restaura listas, fechas, sin asignar y textos; descarta lo que no vale', () => {
      const { bandeja } = montar({
        canal: ['whatsapp', 'fax', 'manual', 'whatsapp'],
        creado_por: 'agente',
        plazo: 'vence_pronto',
        radicada_desde: '2026-02-01',
        radicada_hasta: '2026-02-30',
        assignee_id: 'sin_asignar',
        ciudad: 'Armenia',
        amparo: 'quizas',
      });

      expect(bandeja.parametros()).toEqual({
        canal: ['whatsapp', 'manual'],
        creado_por: ['agente'],
        plazo: 'vence_pronto',
        radicada_desde: '2026-02-01',
        assignee_id: 'sin_asignar',
        ciudad: 'Armenia',
      });
    });

    it('las listas van a la URL como valores repetidos', async () => {
      const { bandeja } = montar();

      bandeja.filtros.canal = ['whatsapp', 'manual'];
      await nextTick();

      expect(router.replace).toHaveBeenCalledWith({
        query: { canal: ['whatsapp', 'manual'] },
      });
    });

    it('una URL con la misma lista no se vuelve a reemplazar', () => {
      const { bandeja } = montar({ canal: ['whatsapp', 'manual'] });

      bandeja.guardarEnUrl();

      expect(router.replace).not.toHaveBeenCalled();
    });

    it('factura y producto esperan 300 ms como el buscador', async () => {
      vi.useFakeTimers();
      const { bandeja, alCambiar } = montar();

      bandeja.filtros.factura = 'FV-1';
      await nextTick();
      vi.advanceTimersByTime(299);
      expect(alCambiar).not.toHaveBeenCalled();

      vi.advanceTimersByTime(1);
      expect(alCambiar).toHaveBeenCalledWith({ factura: 'FV-1', page: 1 });
      vi.useRealTimers();
    });

    it('limpiarTodo deja la bandeja y la URL como al entrar sin parametros', async () => {
      const { bandeja, alCambiar } = montar({
        ciudad: 'Armenia',
        sort: 'radicado',
        direction: 'desc',
        page: '3',
      });
      bandeja.filtros.q = 'pendiente de esperar';

      bandeja.limpiarTodo();
      await nextTick();
      await nextTick();

      expect(bandeja.parametros()).toEqual({});
      expect(bandeja.pagina.value).toBe(1);
      expect(router.replace).toHaveBeenCalledWith({ query: {} });
      expect(alCambiar).toHaveBeenCalledTimes(1);
      expect(alCambiar).toHaveBeenCalledWith({ page: 1 });
    });
  });
});
