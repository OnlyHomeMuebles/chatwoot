import { ref, computed } from 'vue';
import TicketsAPI from 'dashboard/api/tickets';

// Forma canónica para comparar, igual que Helic3::Municipios::Resolver.normalizar:
// minúsculas, sin tildes, sin puntuación, sin los adornos de capital (d.c./d.t./
// distrito capital) y con los espacios colapsados. Así "Bogotá, D.C.", "BOGOTA" y
// "bogota dc" caen todas en "bogota". Si solo se quitaran tildes sin bajar a
// minúsculas, "BOGOTA" dejaría de encontrar "Bogotá".
const ADORNOS = /\b(d\s*c|d\s*t|distrito\s+capital)\b/g;
export const normalizarMunicipio = texto =>
  (texto || '')
    .toLowerCase()
    .normalize('NFD')
    .replace(/\p{Mn}/gu, '') // tildes (marcas diacríticas)
    .replace(/[^a-z0-9\s]/g, ' ') // puntuación → espacio
    .replace(/\s+/g, ' ')
    .trim()
    .replace(ADORNOS, ' ') // adornos de capital
    .replace(/\s+/g, ' ')
    .trim();

/**
 * CIU-04: catálogo DANE de municipios para el selector de ciudad, compartido por el
 * wizard (PqrNuevaPage) y el expediente (PqrDetailPage) para no duplicar. Centraliza:
 * la carga del catálogo, las opciones "Nombre (Departamento)" (el departamento entre
 * paréntesis desambigua los municipios que se llaman igual) y la búsqueda normalizada
 * como el Resolver del backend. El ComboBox usa :use-api-results + @search y muestra
 * las opciones ya filtradas aquí.
 */
export function useMunicipios() {
  const municipios = ref([]);
  const departamentos = ref([]);
  const busqueda = ref('');

  // Si falla, el selector queda vacío pero no bloquea (la ciudad es opcional).
  const cargar = () =>
    TicketsAPI.municipios()
      .then(({ data }) => {
        departamentos.value = data.departamentos;
        municipios.value = data.municipios;
      })
      .catch(() => {});

  // Opciones con label "Nombre (Depto)" y su forma normalizada calculada UNA sola vez
  // por municipio (no en cada tecla de la búsqueda).
  const opcionesBase = computed(() => {
    const deptoPorId = Object.fromEntries(
      departamentos.value.map(d => [d.id, d.nombre])
    );
    return municipios.value.map(m => {
      const label = deptoPorId[m.departamento_id]
        ? `${m.nombre} (${deptoPorId[m.departamento_id]})`
        : m.nombre;
      return { value: m.id, label, norm: normalizarMunicipio(label) };
    });
  });

  // Filtradas por la búsqueda normalizada; sin búsqueda, todas. El ComboBox las
  // muestra tal cual (:use-api-results="true"), sin volver a filtrar.
  const opciones = computed(() => {
    const q = normalizarMunicipio(busqueda.value);
    const lista = q
      ? opcionesBase.value.filter(o => o.norm.includes(q))
      : opcionesBase.value;
    return lista.map(({ value, label }) => ({ value, label }));
  });

  // Fallback para el displayLabel del ComboBox cuando el municipio no está en la lista
  // filtrada o aún no cargó (p. ej. un municipio inactivo de un caso viejo).
  const etiqueta = id =>
    opcionesBase.value.find(o => o.value === id)?.label || '';

  const buscar = texto => {
    busqueda.value = texto ?? '';
  };

  return { municipios, departamentos, cargar, opciones, etiqueta, buscar };
}
