# Tema Nogal · paleta y reglas de uso

Nogal es el tema visual de Helic3. Sale del estilo de marca de Only Home: el
teal de la marca, el marrón nogal de sus muebles y grises cálidos de madera clara
en vez de los grises fríos de Chatwoot. La paleta la aprobó Karen en el mockup v8
(VIS-01). Este documento la fija para que todas las pantallas la usen igual.

## Dónde vive

- `app/javascript/dashboard/assets/scss/helic3/_nogal.scss`: redefine los tokens
  de Chatwoot (`--slate-*`, `--blue-*`…) bajo `:root[data-helic3-theme='nogal']:not(.dark)`.
  No se edita ni un valor de `_next-colors.scss`. Como Tailwind mapea cada clase
  `n-*` a `rgb(var(--token))`, redefinir la variable cambia todas las clases sin
  tocar los componentes.
- `themeHelper.js` (dashboard) y `v3/App.vue` (login y pantallas de acceso) ponen
  `data-helic3-theme="nogal"` en el `<html>`.
- El modo oscuro de Chatwoot (`.dark`) no se toca: Nogal es solo el tema claro.

## Paleta

Cada color tiene 12 pasos, con el mismo uso en todas las familias: 1–2 fondos,
3 fondo suave de un aviso o etiqueta, 4–5 hover y activo, 6–8 bordes, 9 color
sólido, 10 hover del sólido, 11 texto de color, 12 texto fuerte. Los pasos 3, 9
y 11 son los aprobados; los demás se interpolan entre ellos.

| Rol | Token (clase) | Paso 3 · fondo | Paso 9 · sólido | Paso 11 · texto |
|---|---|---|---|---|
| Marca y acción principal | `n-brand`, `n-blue-*` | `230 241 241` | `24 110 112` teal Only Home | `17 82 86` |
| Éxito | `n-teal-*` | `236 242 233` | `62 107 58` verde hoja | `62 107 58` |
| Aviso | `n-amber-*` | `251 241 223` | `138 90 18` ocre | `138 90 18` |
| Error | `n-ruby-*` | `250 235 232` | `180 41 31` ladrillo | `180 41 31` |
| Marca secundaria | `n-iris-*` (y `n-violet-*`) | `239 234 229` | `124 76 42` marrón nogal | `105 65 36` |
| Neutros | `n-slate-*` (y `n-gray-*`) | `243 239 233` | `174 165 155` | `79 71 64` |

Superficies:

| Uso | Valor |
|---|---|
| Lienzo (`bg-n-background`) | `247 245 242` |
| Tarjetas y paneles (`bg-n-solid-1/2/3`) | `255 255 255` |
| Bordes (`n-weak`, `n-strong`, `n-container`) | `232 226 218` / `219 210 199` |
| Texto principal (`n-slate-12`) | `31 27 23` |
| Texto secundario (`n-slate-11` / `n-slate-10`) | `79 71 64` / `117 107 99` |
| Rail lateral | café `36 31 27` con texto claro |
| Foco de campos (`--border-blue`) | teal Only Home al 50 % |

En Nogal no hay morado: `iris` y `violet` se pintan con el marrón nogal.

## Reglas

1. Solo tokens `n-*`. Nada de hex, `rgb()`, colores arbitrarios (`bg-[#…]`) ni la
   paleta por defecto de Tailwind (`bg-gray-100`, `text-blue-600`…). La única
   excepción es `text-white` sobre un sólido 9.
2. Elige el color por su rol, no por cómo se ve: `blue` informa o es la acción
   principal, `teal` es éxito, `amber` aviso, `ruby` error, `iris` el acento de
   marca secundario. `blue` y `teal` se llaman así por Chatwoot, pero en Nogal
   son el teal de la marca y el verde.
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
