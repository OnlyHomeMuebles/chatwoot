# Lectura de fotos de clientes (AGT-08/AGT-09): visión + OCR de respaldo

`Helic3::Agents::LectorDeImagenes` lee el texto de las fotos que el cliente adjunta.
Cuando hay un modelo de visión configurado (`LlmRuntime.modelo_vision`, p. ej.
`gpt-6.1-terra`) lee con **visión**; si la visión falla (API caída, sin llave, timeout)
cae al **OCR local de respaldo**, el binario `tesseract` por `Open3` (sin gema: el
`Gemfile` es upstream y la frontera del fork solo permite tocar `config/routes.rb`). Sin
modelo de visión, el OCR es el único camino. El OCR es un requisito de infraestructura, no
de Ruby: el binario tiene que estar instalado donde corre el código (web y worker de Sidekiq).

## Producción (Dokploy / railpack / nixpacks)

`tesseract-ocr`, `tesseract-ocr-spa` y `libvips-tools` (trae `vipsthumbnail`,
ver sección HEIC/HEIF más abajo) se instalan como paquetes apt en el `deploy`
de `railpack.json` y en el `[phases.setup]` de `nixpacks.toml`. Ambos archivos
se mantienen en sync a propósito.

## Desarrollo local (nativo, sin Docker)

- **macOS (Homebrew)**:
  ```
  brew install tesseract tesseract-lang
  ```
  El formula principal (`tesseract`) solo trae el idioma inglés; `tesseract-lang`
  agrega el resto de idiomas, incluido español (`spa`).
- **Linux (Debian/Ubuntu, apt)**:
  ```
  sudo apt-get install tesseract-ocr tesseract-ocr-spa
  ```

Verificar la instalación:
```
tesseract --list-langs   # debe listar "spa"
bundle exec rake helic3:ocr:diagnostico
```

## Si el binario del OCR falta

`LectorDeImagenes.disponible?` corre `tesseract --list-langs` y confirma que el idioma
configurado (`OCR_IDIOMA`, por defecto `spa`) esté instalado. Solo se memoiza el resultado
`true` (el binario no desaparece a mitad de la vida del worker); un `false` no se memoiza
para siempre, porque puede ser transitorio (p. ej. un timeout al arrancar con el worker
cargado) y se vuelve a confirmar en la siguiente llamada, sin esperar a un reinicio.

`ProcessConversationJob` lo consulta SOLO cuando el turno trae imágenes y lo pasa al agente
en `context[:state][:ocr_disponible]`. No bloquea la lectura: el lector intenta siempre
(visión y, si falla, OCR). Si al final no se pudo leer nada y el OCR no estaba disponible, el
agente no miente: en vez de decir que la foto "no tenía texto legible", dice que no se pudo
leer automáticamente por un problema técnico nuestro y pide el número de factura por el chat
(ver `PqrsAgent.linea_de_imagen`).

## Formatos que tesseract no decodifica (HEIC/HEIF)

tesseract/leptonica no leen HEIC/HEIF — el formato por defecto de las fotos de
iPhone cuando el canal no las convierte antes de llegar (WhatsApp casi siempre
reconvierte a JPEG, pero el widget web y otros canales no). Para esos
content-types, `LectorDeImagenes` normaliza la imagen a PNG (reduciéndola al
lado máximo configurado) con el binario `vipsthumbnail`, del paquete apt
`libvips-tools`, invocado DIRECTAMENTE por `Open3` — mismo patrón y mismo
timeout con SIGKILL que `tesseract` (ver `correr_con_timeout`). El resto de
formatos (JPEG, PNG, etc., la gran mayoría) no paga ningún paso extra.

Revisión de Jhan (PR #112, B1): la primera versión usaba la gema `ruby-vips`
(FFI sobre `libvips.so`) con un `require 'vips'` al cargar la clase — si el
runtime no tenía la librería, ese `require` tumbaba el OCR completo (no solo
HEIC) con un `LoadError`. Invocar el binario por `Open3`, como ya se hace con
tesseract, elimina ese riesgo: si falta `vipsthumbnail`, Open3 levanta
`Errno::ENOENT`, que se rescata por imagen igual que cualquier otro fallo, sin
afectar las demás.

## Docker (desarrollo con `docker-compose`)

El `docker/Dockerfile` de este repo (imagen usada por `docker-compose.yaml`,
no por Dokploy) **no** instala tesseract — es un archivo upstream y el binario
de producción se gestiona por `railpack.json`/`nixpacks.toml`. Quien use
`docker-compose` para desarrollo local necesita instalar tesseract dentro del
contenedor a mano (o reconstruir con un `Dockerfile.override` propio) mientras
no exista una imagen de desarrollo separada para el fork.
