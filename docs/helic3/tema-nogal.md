# Tema Nogal · paleta y reglas de uso

Nogal es el tema visual de Helic3. Desde VIS-09 lleva la paleta de la guía de
diseño digital de Only Home (v3): lienzo crema, tarjetas en blanco cálido, azul
para la acción y navy para el texto y el menú principal. El nombre `nogal` se
conserva en el atributo y en el archivo, aunque del marrón original solo queda el
acento `iris`. Este documento fija la paleta para que todas las pantallas la usen
igual.

## Dónde vive

- `app/javascript/dashboard/assets/scss/helic3/_nogal.scss`: redefine los tokens
  de Chatwoot (`--slate-*`, `--blue-*`…) bajo `:root[data-helic3-theme='nogal']:not(.dark)`.
  No se edita ni un valor de `_next-colors.scss`. Como Tailwind mapea cada clase
  `n-*` a `rgb(var(--token))`, redefinir la variable cambia todas las clases sin
  tocar los componentes.
- `themeHelper.js` (dashboard) y `v3/App.vue` (login y pantallas de acceso) ponen
  `data-helic3-theme="nogal"` en el `<html>`.
- `theme/colors.js`: `n-brand` lee `--brand` del tema, con el azul de Chatwoot
  (`39 129 246`) de respaldo. Es la única línea que se cambió fuera del tema. El
  widget, la encuesta y el portal no cargan Nogal, así que usan el respaldo.
- El modo oscuro de Chatwoot (`.dark`) no se toca: Nogal es solo el tema claro. En
  el dashboard `.dark` va en el `<body>` y el selector del tema mira el `<html>`;
  por eso `_nogal.scss` devuelve ahí `--brand` a su azul y conserva el menú café.

## Paleta

Cada color tiene 12 pasos, con el mismo uso en todas las familias: 1–2 fondos,
3 fondo suave de un aviso o etiqueta, 4–5 hover y activo, 6–8 bordes, 9 color
sólido, 10 hover del sólido, 11 texto de color, 12 texto fuerte. Los pasos 3, 9
y 11 son los del prototipo v3; los demás se interpolan entre ellos.

| Rol | Token (clase) | Paso 3 · fondo | Paso 9 · sólido | Paso 11 · texto |
|---|---|---|---|---|
| Marca y acción principal | `n-brand`, `n-blue-*` | `234 242 255` | `24 91 217` azul Only Home | `17 69 173` |
| Éxito | `n-teal-*` | `226 247 237` | `17 131 84` verde | `8 100 63` |
| Aviso | `n-amber-*` | `255 244 214` | `218 136 0` ámbar | `141 76 0` |
| Error | `n-ruby-*` | `255 230 230` | `210 43 57` rojo | `185 28 28` |
| Marca secundaria | `n-iris-*` (y `n-violet-*`) | `239 234 229` | `124 76 42` marrón nogal | `105 65 36` |
| Neutros | `n-slate-*` | `244 240 232` marfil | `174 165 155` | `72 78 89` |
| Inactivo | `n-gray-*` | `243 244 246` | `174 165 155` | `75 85 99` |

El botón principal (`bg-n-brand`) pasa a `n-blue-10` (`17 69 173`) con el puntero o
el foco de teclado. La regla está en `_nogal.scss`; no hay que repetirla.

Superficies:

| Uso | Valor |
|---|---|
| Lienzo (`bg-n-background`) | `250 248 244` crema |
| Tarjetas, paneles, listas y campos (`bg-n-solid-1/2/3`, `bg-n-surface-1/2`, `bg-n-card`) | `255 253 249` blanco cálido |
| Cabeceras y fondos neutros (`bg-n-slate-3`) | `244 240 232` marfil |
| Bordes (`n-weak` y `n-container` / `n-strong`) | `223 217 207` / `219 210 199` |
| Texto principal (`n-slate-12`) | `18 28 46` navy |
| Texto secundario (`n-slate-11` / `n-slate-10`) | `72 78 89` / `97 94 89` |
| Burbuja del agente / nota privada | `219 234 254` / `255 244 214` |
| Foco de campos (`--border-blue`) | azul Only Home al 50 % |

`surface-1` va en blanco cálido y no en marfil: pinta la lista de conversaciones,
Contactos, Informes y Ajustes.

Menú principal (`[data-helic3-rail]`): fondo navy `18 28 46`, texto `255 255 255` /
`229 231 235`, iconos `156 163 175` y contadores en blanco sobre `51 65 85`. El menú
de perfil toma el mismo navy.

En Nogal no hay morado: `iris` y `violet` se pintan con el marrón nogal.

## Reglas

1. Solo tokens `n-*`. Nada de hex, `rgb()`, colores arbitrarios (`bg-[#…]`) ni la
   paleta por defecto de Tailwind (`bg-gray-100`, `text-blue-600`…). La única
   excepción es `text-white` sobre un sólido 9.
2. Elige el color por su rol, no por cómo se ve: `blue` informa o es la acción
   principal, `teal` es éxito, `amber` aviso, `ruby` error, `iris` el acento de
   marca secundario. `teal` se llama así por Chatwoot, pero en Nogal es el verde.
3. Para avisos y etiquetas, usa la combinación 3 / 6 / 11: fondo `bg-n-amber-3`,
   borde `border-n-amber-6`, texto `text-n-amber-11`.
4. Las series de las gráficas van en este orden: `blue`, `teal`, `iris`, `amber`,
   `ruby`, `slate-10` (`MultiSeriesBarChart`). No uses `violet` junto a `iris`:
   en Nogal son el mismo marrón.
5. Para cambiar un color, cambia su valor en `_nogal.scss` y en esta tabla, en el
   mismo PR. No lo pises en un componente.

## Lo que Nogal no cubre

- Modo oscuro: es el de Chatwoot.
- Super Admin: es la consola de Chatwoot, con su propia hoja de estilos.
- El widget de chat del sitio web y el portal del Centro de ayuda: tienen su
  propio color de marca, que se configura en cada bandeja o portal.
