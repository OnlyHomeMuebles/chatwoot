import { useMunicipios } from '../useMunicipios';
import TicketsAPI from 'dashboard/api/tickets';

vi.mock('dashboard/api/tickets', () => ({
  default: { municipios: vi.fn() },
}));

const DATA = {
  departamentos: [
    { id: 1, nombre: 'Bogotá, D.C.' },
    { id: 2, nombre: 'Antioquia' },
    { id: 3, nombre: 'Quindío' },
  ],
  municipios: [
    { id: 11001, nombre: 'Bogotá, D.C.', departamento_id: 1 },
    { id: 5001, nombre: 'Medellín', departamento_id: 2 },
    { id: 63001, nombre: 'Armenia', departamento_id: 3 },
  ],
};

const cargado = async () => {
  TicketsAPI.municipios.mockResolvedValue({ data: DATA });
  const m = useMunicipios();
  await m.cargar();
  return m;
};

describe('useMunicipios', () => {
  beforeEach(() => vi.clearAllMocks());

  it('carga municipios y departamentos del catálogo', async () => {
    const m = await cargado();
    expect(m.opciones.value).toHaveLength(3);
  });

  it('arma la etiqueta "Nombre (Departamento)"', async () => {
    const m = await cargado();
    expect(m.opciones.value).toContainEqual({
      value: 5001,
      label: 'Medellín (Antioquia)',
    });
  });

  it('etiqueta(id) devuelve el label del municipio', async () => {
    const m = await cargado();
    expect(m.etiqueta(63001)).toBe('Armenia (Quindío)');
  });

  it('busca sin importar mayúsculas (BOGOTA encuentra Bogotá)', async () => {
    const m = await cargado();
    m.buscar('BOGOTA');
    expect(m.opciones.value.map(o => o.value)).toEqual([11001]);
  });

  it('busca ignorando tildes y puntuación (Bogotá, D.C.)', async () => {
    const m = await cargado();
    m.buscar('Bogotá, D.C.');
    expect(m.opciones.value.map(o => o.value)).toEqual([11001]);
  });

  it('busca ignorando los adornos de capital (bogota dc)', async () => {
    const m = await cargado();
    m.buscar('bogota dc');
    expect(m.opciones.value.map(o => o.value)).toEqual([11001]);
  });

  it('MEDELLIN encuentra Medellín', async () => {
    const m = await cargado();
    m.buscar('MEDELLIN');
    expect(m.opciones.value.map(o => o.value)).toEqual([5001]);
  });

  it('sin búsqueda devuelve todas las opciones', async () => {
    const m = await cargado();
    m.buscar('');
    expect(m.opciones.value).toHaveLength(3);
  });
});
