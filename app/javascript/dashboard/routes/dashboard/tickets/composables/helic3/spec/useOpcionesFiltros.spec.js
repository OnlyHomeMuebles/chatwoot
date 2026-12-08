import PqrInboxAPI from 'dashboard/api/pqr';
import { useOpcionesFiltros } from '../useOpcionesFiltros';

vi.mock('dashboard/api/pqr', () => ({ default: { filtros: vi.fn() } }));

const respuesta = data => Promise.resolve({ data });

describe('useOpcionesFiltros — opciones y conteos de la bandeja (BAN-07)', () => {
  it('pide las opciones con los parametros de la vista y expone los conteos', async () => {
    PqrInboxAPI.filtros.mockReturnValue(
      respuesta({
        total: 3,
        ciudad: [{ value: 'Armenia', label: 'Armenia', count: 2 }],
      })
    );
    const { opciones, cargarOpciones, conteo } = useOpcionesFiltros();

    await cargarOpciones({ plazo: 'vencida' });

    expect(PqrInboxAPI.filtros).toHaveBeenCalledWith(
      { plazo: 'vencida' },
      { signal: expect.any(AbortSignal) }
    );
    expect(opciones.value.total).toBe(3);
    expect(conteo('ciudad', 'Armenia')).toBe(2);
    expect(conteo('ciudad', 'Cali')).toBeNull();
  });

  it('una respuesta vieja no pisa la nueva', async () => {
    let resolverVieja;
    PqrInboxAPI.filtros
      .mockImplementationOnce(
        (_params, { signal }) =>
          new Promise((resolve, reject) => {
            resolverVieja = () => resolve({ data: { total: 1 } });
            signal.addEventListener('abort', () =>
              reject(Object.assign(new Error('abort'), { name: 'AbortError' }))
            );
          })
      )
      .mockReturnValueOnce(respuesta({ total: 9 }));
    const { opciones, cargarOpciones } = useOpcionesFiltros();

    const vieja = cargarOpciones({ ciudad: 'A' });
    await cargarOpciones({ ciudad: 'B' });
    resolverVieja();
    await vieja;

    expect(opciones.value.total).toBe(9);
  });

  it('si falla, conserva las opciones que tenia', async () => {
    PqrInboxAPI.filtros
      .mockReturnValueOnce(respuesta({ total: 4 }))
      .mockReturnValueOnce(Promise.reject(new Error('500')));
    const { opciones, cargarOpciones } = useOpcionesFiltros();

    await cargarOpciones({});
    await cargarOpciones({});

    expect(opciones.value.total).toBe(4);
  });
});
