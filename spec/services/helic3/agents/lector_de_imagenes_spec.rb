# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Agents::LectorDeImagenes do
  # ssrf_filter resuelve el host antes de pedir permiso: sin esto, el dominio
  # de prueba no resuelve a nada y SafeFetch lo rechaza antes de llegar a WebMock.
  before do
    allow(Resolv).to receive(:getaddresses).and_call_original
    allow(Resolv).to receive(:getaddresses).with('cdn.chatwoot.test').and_return(['93.184.216.34'])
  end

  def responder_con_imagen(url, cuerpo: File.read(Rails.root.join('spec/assets/avatar.png')))
    stub_request(:get, url).to_return(status: 200, body: cuerpo, headers: { 'Content-Type' => 'image/png' })
  end

  it 'devuelve nil si no hay imagenes' do
    expect(described_class.leer(nil)).to be_nil
    expect(described_class.leer([])).to be_nil
  end

  it 'descarga la imagen via SafeFetch (protegido contra SSRF) y devuelve el texto que lee tesseract' do
    url = 'https://cdn.chatwoot.test/factura.jpg'
    responder_con_imagen(url)
    expect(described_class).to receive(:ocr).with(a_string_matching(%r{\A/})).and_return('Factura N.° 8821')

    expect(described_class.leer([url])).to eq('Factura N.° 8821')
  end

  # Opt-in: con un modelo de vision configurado (LlmRuntime.modelo_vision), la imagen se lee con el
  # modelo (gpt-6.1-terra) en vez del OCR local. Sin el parametro queda el OCR (los tests de arriba).
  it 'con un modelo de vision configurado, lee con el modelo y no con el OCR local' do
    url = 'https://cdn.chatwoot.test/factura.jpg'
    responder_con_imagen(url)
    allow(Helic3::Agents::LlmRuntime).to receive(:modelo_vision).and_return('gpt-6.1-terra')
    allow_any_instance_of(described_class).to receive(:leer_con_vision) # rubocop:disable RSpec/AnyInstance
      .and_return('Cliente Ana Ruiz, factura 8821, sofá descosido')
    expect(described_class).not_to receive(:ocr)

    expect(described_class.leer([url])).to eq('Cliente Ana Ruiz, factura 8821, sofá descosido')
  end

  it 'si la lectura con vision falla, cae al OCR local (nunca deja la imagen sin leer)' do
    url = 'https://cdn.chatwoot.test/factura.jpg'
    responder_con_imagen(url)
    allow(Helic3::Agents::LlmRuntime).to receive(:modelo_vision).and_return('gpt-6.1-terra')
    allow(Llm::Config).to receive(:with_api_key).and_raise(StandardError, 'API caida')
    expect(described_class).to receive(:ocr).and_return('Factura N.° 8821')

    expect(described_class.leer([url])).to eq('Factura N.° 8821')
  end

  it 'corta y cae al OCR si la lectura con vision excede TIMEOUT_VISION (no cuelga Sidekiq)' do
    url = 'https://cdn.chatwoot.test/factura.jpg'
    responder_con_imagen(url)
    stub_const("#{described_class}::TIMEOUT_VISION", 0.1)
    allow(Helic3::Agents::LlmRuntime).to receive(:modelo_vision).and_return('gpt-6.1-terra')
    allow(Llm::Config).to receive(:with_api_key) { sleep 0.5 } # se demora mas que el tope
    allow(Rails.logger).to receive(:warn)
    expect(described_class).to receive(:ocr).and_return('Factura N.° 8821')

    expect(described_class.leer([url])).to eq('Factura N.° 8821')
  end

  it 'concatena el texto de varias imagenes, separado por un delimitador' do
    url1 = 'https://cdn.chatwoot.test/factura.jpg'
    url2 = 'https://cdn.chatwoot.test/cedula.jpg'
    responder_con_imagen(url1)
    responder_con_imagen(url2)
    allow(described_class).to receive(:ocr).and_return('Factura 8821', 'CC 1032456789')

    expect(described_class.leer([url1, url2])).to eq("Factura 8821\n---\nCC 1032456789")
  end

  it 'devuelve nil cuando tesseract no encuentra texto (foto del producto, no de un documento)' do
    url = 'https://cdn.chatwoot.test/silla-rota.jpg'
    responder_con_imagen(url)
    allow(described_class).to receive(:ocr).and_return('   ')

    expect(described_class.leer([url])).to be_nil
  end

  it 'una imagen que falla no borra el texto que ya se leyo de las demas' do
    url_buena = 'https://cdn.chatwoot.test/factura.jpg'
    url_mala = 'https://cdn.chatwoot.test/rota.jpg'
    responder_con_imagen(url_buena)
    stub_request(:get, url_mala).to_timeout
    allow(described_class).to receive(:ocr).and_return('Factura 8821')
    allow(Rails.logger).to receive(:error)

    expect(described_class.leer([url_buena, url_mala])).to eq('Factura 8821')
    expect(Rails.logger).to have_received(:error).with(a_string_matching(/lector_de_imagenes fallo con #{url_mala}/))
  end

  it 'rechaza un content-type que no sea imagen (SafeFetch), sin tumbar el job' do
    url = 'https://cdn.chatwoot.test/no-es-imagen'
    stub_request(:get, url).to_return(status: 200, body: '<html></html>', headers: { 'Content-Type' => 'text/html' })
    expect(Rails.logger).to receive(:error).with(a_string_matching(/lector_de_imagenes fallo/))

    expect(described_class.leer([url])).to be_nil
  end

  it 'corta y sigue si el OCR se cuelga mas de TIMEOUT_OCR, sin tumbar el job' do
    url = 'https://cdn.chatwoot.test/factura.jpg'
    responder_con_imagen(url)
    allow(described_class).to receive(:ocr).and_raise(Timeout::Error)
    expect(Rails.logger).to receive(:error).with(a_string_matching(/lector_de_imagenes fallo/))

    expect(described_class.leer([url])).to be_nil
  end

  it 'devuelve nil (y deja rastro en el log) si la descarga falla, sin tumbar el job' do
    url = 'https://cdn.chatwoot.test/foto.jpg'
    stub_request(:get, url).to_raise(SocketError)
    expect(Rails.logger).to receive(:error).with(a_string_matching(/lector_de_imagenes fallo/))

    expect(described_class.leer([url])).to be_nil
  end

  # Chatwoot arma la URL del adjunto con FRONTEND_URL (0.0.0.0/localhost en
  # desarrollo Docker). Esa URL sirve para el navegador del cliente, pero este
  # worker de Sidekiq vive en OTRO contenedor: su `localhost` es él mismo y a
  # `0.0.0.0` nadie se conecta. Por eso reescribimos SOLO esos hosts de bucle
  # local al host interno del servicio (rails:3000) antes de descargar.
  it 'reescribe el host de bucle local al host interno del servicio antes de descargar' do
    stub_const("#{described_class}::HOST_INTERNO", 'rails:3000')
    allow(Resolv).to receive(:getaddresses).with('rails').and_return(['93.184.216.34'])
    url_navegador = 'http://0.0.0.0:3000/rails/active_storage/blobs/factura.jpg'
    url_interna = 'http://rails:3000/rails/active_storage/blobs/factura.jpg'
    responder_con_imagen(url_interna)
    allow(described_class).to receive(:ocr).and_return('Factura 8821')

    expect(described_class.leer([url_navegador])).to eq('Factura 8821')
    expect(a_request(:get, url_navegador)).not_to have_been_made
    expect(a_request(:get, url_interna)).to have_been_made
  end

  it 'no toca una URL externa (CDN de WhatsApp/Instagram): su host no es de bucle local' do
    url = 'https://cdn.chatwoot.test/factura.jpg'
    responder_con_imagen(url)
    allow(described_class).to receive(:ocr).and_return('ok')

    expect(described_class.leer([url])).to eq('ok')
    expect(a_request(:get, url)).to have_been_made
  end

  describe '.ocr (motor tesseract por Open3)' do
    # wait_thr real (un objeto con pid/join) para no usar dobles sin verificar.
    def stub_tesseract(salida_texto, finished:)
      hilo = Object.new
      hilo.define_singleton_method(:pid) { 4242 }
      hilo.define_singleton_method(:join) { |_timeout| finished ? self : nil }
      allow(Open3).to receive(:popen2) do |*_args, &blk|
        blk.call(StringIO.new, StringIO.new(salida_texto), hilo)
      end
      hilo
    end

    it 'devuelve el texto de tesseract sin espacios sobrantes' do
      stub_tesseract("  Factura 8821 \n", finished: true)

      expect(described_class.ocr('/tmp/factura.png')).to eq('Factura 8821')
    end

    it 'mata el proceso hijo y levanta Timeout::Error si tesseract se cuelga' do
      stub_tesseract('', finished: false)
      allow(Process).to receive(:kill)

      expect { described_class.ocr('/tmp/lenta.png') }.to raise_error(Timeout::Error)
      expect(Process).to have_received(:kill).with('KILL', 4242)
    end
  end

  # AGT-09: tesseract y el modelo de vision directo no decodifican HEIC/HEIF (iPhone); se
  # normalizan a PNG con vipsthumbnail ANTES de elegir camino, para que sirva a ambos.
  describe 'HEIC/HEIF (formato del iPhone)' do
    it 'normaliza a PNG con vipsthumbnail ANTES de leer, y lee el PNG' do
      url = 'https://cdn.chatwoot.test/foto.heic'
      stub_request(:get, url).to_return(status: 200, body: File.read(Rails.root.join('spec/assets/avatar.png')),
                                        headers: { 'Content-Type' => 'image/heic' })
      expect(described_class).to receive(:normalizar).with(a_string_matching(%r{\A/}), a_string_matching(/\.png\z/))
      expect(described_class).to receive(:ocr).with(a_string_matching(/\.png\z/)).and_return('Factura 8821')

      expect(described_class.leer([url])).to eq('Factura 8821')
    end

    it 'un JPEG/PNG normal no paga el paso de normalizacion' do
      url = 'https://cdn.chatwoot.test/factura.jpg'
      responder_con_imagen(url)
      expect(described_class).not_to receive(:normalizar)
      allow(described_class).to receive(:ocr).and_return('Factura 8821')

      expect(described_class.leer([url])).to eq('Factura 8821')
    end

    it 'mata vipsthumbnail si se cuelga al normalizar (mismo mecanismo que el OCR)' do
      hilo = Object.new
      hilo.define_singleton_method(:pid) { 777 }
      hilo.define_singleton_method(:join) { |_timeout| nil }
      allow(Open3).to receive(:popen2) { |*_args, &blk| blk.call(StringIO.new, StringIO.new(''), hilo) }
      allow(Process).to receive(:kill)

      expect { described_class.normalizar('/tmp/foto.heic', '/tmp/foto.png') }.to raise_error(Timeout::Error)
      expect(Process).to have_received(:kill).with('KILL', 777)
    end
  end

  describe '.disponible? (OCR de respaldo instalado)' do
    before { described_class.instance_variable_set(:@disponible, nil) }
    after { described_class.instance_variable_set(:@disponible, nil) }

    it 'memoiza el true: no vuelve a consultar tesseract' do
      allow(described_class).to receive(:idioma_instalado?).and_return(true)
      2.times { described_class.disponible? }
      expect(described_class).to have_received(:idioma_instalado?).once
    end

    it 'NO memoiza el false: lo reconsulta cada vez (puede ser transitorio)' do
      allow(described_class).to receive(:idioma_instalado?).and_return(false)
      2.times { described_class.disponible? }
      expect(described_class).to have_received(:idioma_instalado?).twice
    end
  end
end
