import { etiquetaMes, etiquetaTrimestre, nombreMes } from '../fecha';

describe('helper/helic3/fecha (IND-21)', () => {
  it('nombra el mes con mayúscula inicial', () => {
    expect(nombreMes(1, 'es')).toBe('Enero');
    expect(nombreMes(9, 'en')).toBe('September');
  });

  it('pasa "2026-01" a "Enero", y a "Enero 2026" si la vista mezcla años', () => {
    expect(etiquetaMes('2026-01', 'es')).toBe('Enero');
    expect(etiquetaMes('2026-01', 'es', true)).toBe('Enero 2026');
  });

  it('pasa los trimestres a "T1 (Ene–Mar)"', () => {
    expect(etiquetaTrimestre('2026-T1', 'es')).toBe('T1 (Ene–Mar)');
    expect(etiquetaTrimestre('T3', 'es')).toBe('T3 (Jul–Sep)');
    expect(etiquetaTrimestre('T4', 'es')).toBe('T4 (Oct–Dic)');
    expect(etiquetaTrimestre('2026-T2', 'es', true)).toBe('T2 (Abr–Jun) 2026');
    expect(etiquetaTrimestre('2026-T3', 'en')).toBe('T3 (Jul–Sep)');
  });
});
