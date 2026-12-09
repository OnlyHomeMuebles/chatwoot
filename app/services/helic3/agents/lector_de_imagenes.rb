# frozen_string_literal: true

require 'open3'
require 'timeout'
require 'tempfile'

# AGT-08: lee el texto de las fotos que el cliente adjunta, con el binario local
# `tesseract`, invocado DIRECTAMENTE por Open3 (sin gema).
#
# Por que Open3 y no una gema envoltorio (rtesseract): el Gemfile es de upstream y
# la frontera del fork solo permite tocar `config/routes.rb`; agregar una gema deja
# conflictos permanentes en Gemfile.lock al sincronizar. Ademas, envolver el
# shell-out con Timeout.timeout NO mata el proceso externo: un `tesseract` colgado
# con una imagen corrupta seguiria consumiendo CPU del worker. Con Open3 tenemos el
# pid y lo matamos con SIGKILL al vencer el timeout (ver .ocr).
#
# Corre DETERMINISTA como paso previo del job (ProcessConversationJob), no como
# una tool que el modelo deba acordarse de llamar — el mismo espiritu que
# AGT-06/AGT-07, que tampoco dejan en manos del LLM algo que debe pasar SIEMPRE
# que hay una foto. Probando la version anterior (una tool "analizar_imagen"
# que el agente debia invocar) se comprobo en vivo que el modelo a veces
# responde "no tiene texto legible" SIN haber llamado la tool — inventa el
# resultado. Un bot de atencion al cliente no puede alucinar que revisó una
# evidencia. Por eso el texto se lee siempre y se inyecta ya resuelto en las
# instrucciones del agente (ver PqrsAgent.contextual_instructions): el modelo
# nunca decide si "vale la pena" mirar la foto, ya la tiene leida.
#
# Limite real y deliberado: SOLO lee texto legible (un numero de factura, una
# cedula). No describe objetos, colores ni daños visuales — eso es entender
# una imagen, no reconocimiento de texto, y ningun motor local/gratuito lo hace
# hoy. Quien consuma el resultado no debe prometer mas de lo que da.
#
# Requisito de infraestructura (no de Ruby): el binario `tesseract` debe estar
# instalado en el servidor, con el paquete del idioma que se vaya a leer. En este
# repo ya viene en docker/Dockerfile (tesseract-ocr + tesseract-ocr-data-spa).
class Helic3::Agents::LectorDeImagenes
  IDIOMA = ENV.fetch('OCR_IDIOMA', 'spa')
  # Evita que una imagen enorme o una descarga lenta trabe el job del agente.
  TIMEOUT_DESCARGA = 10
  # tesseract corre como proceso externo: sin tope, una imagen compleja o corrupta
  # puede colgar el worker de Sidekiq indefinidamente. Al vencer, se mata el proceso.
  TIMEOUT_OCR = 15
  # La lectura con vision es una peticion HTTP al API del modelo; sin tope propio podria
  # colgar el worker de Sidekiq si el proveedor se demora. A diferencia del shell-out de
  # tesseract, aqui Timeout.timeout SI interrumpe la operacion (es una llamada de red en
  # Ruby, no un proceso externo), y al vencer cae al OCR por el mismo rescue de leer_con_vision.
  TIMEOUT_VISION = 25
  # Chequeo de que el OCR de respaldo esta instalado (tesseract --list-langs). Rapido:
  # ENOENT responde al instante; solo paga el timeout si de verdad se cuelga.
  TIMEOUT_DISPONIBLE = 5
  # AGT-09: tesseract/leptonica no decodifican HEIC/HEIF (formato por defecto del iPhone).
  # Se normalizan a PNG con vipsthumbnail (libvips-tools) ANTES de leer, acotando el lado a
  # LADO_MAXIMO_NORMALIZAR: reduce antes de escribir (una foto de 48MP no trabaja de mas) y el
  # proceso SI se puede matar con SIGKILL si se cuelga (ver correr_con_timeout).
  TIMEOUT_NORMALIZAR = 10
  LADO_MAXIMO_NORMALIZAR = 4000
  FORMATOS_SIN_SOPORTE_DIRECTO = %w[image/heic image/heif image/heic-sequence image/heif-sequence].freeze
  # Instruccion para el modelo de vision (cuando esta configurado). Texto plano, sin inventar.
  PROMPT_VISION = <<~TXT
    Eres el lector de evidencias de atencion al cliente de Only Home. Mira la imagen y responde en
    texto plano, SIN inventar nada:
    - Si es una FACTURA u orden: extrae lo que veas (nombre, cedula, ciudad, direccion, numero de
      factura, producto).
    - Si es la foto de un PRODUCTO: describe brevemente el dano o estado visible (rayado, roto,
      descosido, incompleto...).
    Devuelve solo lo que realmente se ve. Si no hay nada legible ni util, responde vacio.
  TXT

  # Hosts de "bucle local": Chatwoot arma la URL del adjunto con FRONTEND_URL
  # (0.0.0.0 / localhost en desarrollo Docker). Esa URL sirve para el NAVEGADOR
  # del cliente, pero este lector corre en el contenedor de Sidekiq, cuyo
  # `localhost` es él mismo y que a `0.0.0.0` no se puede conectar. Reescribimos
  # SOLO estos hosts al host interno del servicio antes de descargar.
  HOSTS_LOCALES = %w[0.0.0.0 localhost 127.0.0.1].freeze
  # Host interno alcanzable entre contenedores (nombre del servicio en Docker
  # Compose). Es inofensivo en produccion: alli FRONTEND_URL es el dominio
  # publico real, su host nunca esta en HOSTS_LOCALES y el reescrito no dispara.
  # Nota: el fetch a un host interno (IP privada) requiere que SafeFetch tenga
  # SAFE_FETCH_ALLOW_PRIVATE_NETWORK habilitado; si no, el filtro SSRF lo bloquea.
  HOST_INTERNO = ENV.fetch('OCR_HOST_INTERNO', 'rails:3000')

  def self.leer(urls)
    new.leer(urls)
  end

  # AGT-09: el OCR de respaldo (tesseract) se instala por railpack/nixpacks. Si un despliegue se
  # queda sin el paquete, cada lectura fallaria en silencio y el agente le diria al cliente que la
  # foto no tenia texto legible, lo cual seria falso. disponible? lo chequea para que el consumidor
  # (PqrsAgent) de un mensaje honesto. Solo se memoiza el `true`: un `false` puede ser transitorio
  # (timeout con el worker cargado), y memoizarlo apagaria el OCR hasta el proximo reinicio.
  def self.disponible?
    return true if @disponible

    @disponible = idioma_instalado?
  end

  def self.idioma_instalado?
    salida = correr_con_timeout('tesseract', '--list-langs', timeout: TIMEOUT_DISPONIBLE, combinar_stderr: true)
    salida.lines.map(&:strip).include?(IDIOMA)
  rescue StandardError
    false
  end
  private_class_method :idioma_instalado?

  # Corre `tesseract <archivo> stdout -l <IDIOMA>` y devuelve el texto; la stderr se descarta.
  def self.ocr(ruta)
    correr_con_timeout('tesseract', ruta, 'stdout', '-l', IDIOMA, timeout: TIMEOUT_OCR).strip
  end

  # Reescribe ruta_original como PNG en ruta_destino, con el lado acotado a LADO_MAXIMO_NORMALIZAR.
  # vipsthumbnail (libvips-tools) decodifica HEIC/HEIF, que tesseract no entiende.
  def self.normalizar(ruta_original, ruta_destino)
    lado = "#{LADO_MAXIMO_NORMALIZAR}x#{LADO_MAXIMO_NORMALIZAR}"
    correr_con_timeout('vipsthumbnail', ruta_original, '-s', lado, '-o', ruta_destino, timeout: TIMEOUT_NORMALIZAR)
  end

  # Corre un binario externo con el pid vivo para matarlo con SIGKILL si se cuelga mas del timeout
  # (Timeout.timeout por si solo NO mata el proceso externo: seguiria consumiendo CPU del worker).
  # La comparten ocr, idioma_instalado? y normalizar.
  def self.correr_con_timeout(*comando, timeout:, combinar_stderr: false)
    err = combinar_stderr ? %i[child out] : File::NULL
    Open3.popen2(*comando, err: err) do |entrada, salida, hilo|
      entrada.close
      # se lee en un hilo aparte para no bloquear si el comando llena el buffer del pipe
      lector = Thread.new { salida.read }
      if hilo.join(timeout)
        lector.value.to_s
      else
        Process.kill('KILL', hilo.pid)
        lector.kill
        raise Timeout::Error, "#{comando.first} excedio el limite de #{timeout}s"
      end
    end
  end
  private_class_method :correr_con_timeout

  # nil si no hay imagenes, o si ninguna trae texto legible; el texto unido
  # (varias imagenes, separadas) si encuentra algo. Una imagen que falla
  # (descarga, formato corrupto, timeout) NUNCA debe descartar el texto que sí
  # se pudo leer de las demás -- por eso cada una corre en su propio rescue,
  # no uno solo alrededor de todo el lote.
  def leer(urls)
    return nil if urls.blank?

    textos = urls.filter_map { |url| leer_texto_seguro(url) }
    textos.presence&.join("\n---\n")
  end

  private

  def leer_texto_seguro(url)
    url = reescribir_host_interno(url)
    leer_texto(url).presence
  rescue StandardError => e
    Rails.logger.error("[Helic3] lector_de_imagenes fallo con #{url}: #{e.class}: #{e.message}")
    nil
  end

  # Cambia SOLO el host cuando es de bucle local (ver HOSTS_LOCALES); una URL
  # externa (CDN de WhatsApp/Instagram) se devuelve intacta. Si la URL viene
  # mal formada, se devuelve tal cual y el fetch fallará con su rescue de siempre.
  def reescribir_host_interno(url)
    return url if HOST_INTERNO.blank?

    uri = URI.parse(url)
    return url unless HOSTS_LOCALES.include?(uri.host)

    host, sep, port = HOST_INTERNO.rpartition(':')
    if sep.empty?
      uri.host = HOST_INTERNO
    else
      uri.host = host
      uri.port = port.to_i
    end
    uri.to_s
  rescue URI::InvalidURIError
    url
  end

  # SafeFetch (ya usado en el resto del repo para URLs externas) filtra SSRF y
  # restringe el content-type a imagen; Down.download crudo no tenia ninguna
  # de las dos protecciones y la URL puede venir de un canal externo
  # (Attachment#external_url en WhatsApp/Instagram/Messenger no es un dominio
  # propio de Chatwoot).
  def leer_texto(url)
    modelo = Helic3::Agents::LlmRuntime.modelo_vision
    SafeFetch.fetch(url, allowed_content_type_prefixes: ['image/'], read_timeout: TIMEOUT_DESCARGA) do |archivo|
      con_formato_legible(archivo) do |ruta|
        if modelo.present?
          leer_con_vision(ruta, modelo)
        else
          self.class.ocr(ruta)
        end
      end
    end
  end

  # HEIC/HEIF (el formato por defecto del iPhone) no los entienden ni tesseract ni, de forma
  # fiable, el modelo de vision; se normalizan a PNG con vipsthumbnail ANTES de elegir camino,
  # para que sirva igual a la vision y al OCR. Un formato ya soportado se usa tal cual. El
  # Tempfile se mantiene vivo durante toda la lectura: si solo se devolviera la ruta, el GC
  # podria borrarlo (via el finalizer de Tempfile) mientras todavia se esta leyendo.
  def con_formato_legible(archivo)
    return yield(archivo.tempfile.path) unless FORMATOS_SIN_SOPORTE_DIRECTO.include?(archivo.content_type)

    convertido = Tempfile.new(['helic3-ocr-normalizado', '.png'])
    begin
      self.class.normalizar(archivo.tempfile.path, convertido.path)
      yield convertido.path
    ensure
      convertido.close!
    end
  end

  # Opt-in (LlmRuntime.modelo_vision, p. ej. gpt-6.1-terra): a diferencia del OCR, el modelo de vision
  # ENTIENDE la imagen — lee la factura Y describe el dano del producto. Si falla (API caida, modelo
  # sin vision, sin llave) cae al OCR local para no dejar la imagen sin leer.
  def leer_con_vision(ruta, modelo)
    Timeout.timeout(TIMEOUT_VISION) do
      Llm::Config.with_api_key(Helic3::Agents::LlmRuntime.api_key, api_base: Helic3::Agents::LlmRuntime.api_base) do |context|
        context.chat(model: modelo, provider: :openai, assume_model_exists: true)
               .ask(PROMPT_VISION, with: ruta).content.to_s.strip
      end
    end
  rescue StandardError => e
    Rails.logger.warn("[Helic3] lector de imagenes con vision (#{modelo}) fallo, cae a OCR: #{e.class}: #{e.message}")
    self.class.ocr(ruta)
  end
end
