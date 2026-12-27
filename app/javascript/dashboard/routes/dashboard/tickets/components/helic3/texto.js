const TILDES = /\p{Diacritic}/gu;

// Para buscar sin distinguir tildes ni mayusculas: «logistica» encuentra «Logística».
export const normalizar = texto =>
  String(texto ?? '')
    .normalize('NFD')
    .replace(TILDES, '')
    .toLowerCase();

// Codigo a partir del nombre: minusculas, numeros y guion bajo, como lo valida el
// servidor (Helic3::Catalogo::Comun).
export const comoCodigo = nombre =>
  normalizar(nombre)
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '');
