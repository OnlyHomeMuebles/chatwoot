# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::WebhookHandler do
  let(:incoming_payload) do
    {
      event: 'message_created',
      message_type: 'incoming',
      private: false,
      id: 555,
      content: '¿Cuánto cuesta el Sofá Modular Santorini?',
      conversation: { id: 7, account_id: 1, status: 'pending' },
      account: { id: 1 }
    }
  end

  before { allow(Redis::Alfred).to receive(:set).and_return('OK') }

  it 'encola el procesamiento con el contexto de la conversación para un mensaje entrante' do
    expect { described_class.new(incoming_payload).process }
      .to have_enqueued_job(Helic3::ProcessConversationJob)
      .with(account_id: 1, conversation_id: 7, content: '¿Cuánto cuesta el Sofá Modular Santorini?',
            imagenes: [], hay_adjuntos: false)
  end

  it 'ignora un mensaje sin texto y sin adjuntos' do
    expect { described_class.new(incoming_payload.merge(content: '')).process }
      .not_to have_enqueued_job(Helic3::ProcessConversationJob)
  end

  it 'no responde si la conversación ya fue escalada a un humano (estado open)' do
    expect { described_class.new(incoming_payload.merge(conversation: { id: 7, account_id: 1, status: 'open' })).process }
      .not_to have_enqueued_job(Helic3::ProcessConversationJob)
  end

  it 'ignora los mensajes salientes (los del propio agente)' do
    expect { described_class.new(incoming_payload.merge(message_type: 'outgoing')).process }
      .not_to have_enqueued_job(Helic3::ProcessConversationJob)
  end

  it 'ignora las notas privadas' do
    expect { described_class.new(incoming_payload.merge(private: true)).process }
      .not_to have_enqueued_job(Helic3::ProcessConversationJob)
  end

  it 'ignora eventos que no sean message_created' do
    expect { described_class.new(incoming_payload.merge(event: 'conversation_updated')).process }
      .not_to have_enqueued_job(Helic3::ProcessConversationJob)
  end

  it 'es idempotente ante reintentos del webhook con el mismo id de mensaje' do
    allow(Redis::Alfred).to receive(:set).and_return('OK', nil)

    expect { described_class.new(incoming_payload).process }.to have_enqueued_job(Helic3::ProcessConversationJob)
    expect { described_class.new(incoming_payload).process }.not_to have_enqueued_job(Helic3::ProcessConversationJob)
  end

  # AGT-08 + EVI-02: un mensaje solo con foto (sin texto) hace las DOS cosas, no
  # una en lugar de la otra -- son necesidades distintas. El agente responde
  # igual (con lo que el OCR haya leido, ver ProcessConversationJob), y la
  # evidencia se vincula al expediente por su cuenta como red de seguridad
  # independiente (si el job del agente fallara, el documento igual queda).
  describe 'mensajes con adjuntos' do
    let(:solo_imagen_payload) do
      incoming_payload.merge(
        content: '',
        attachments: [
          { file_type: 'image', data_url: 'https://cdn.chatwoot.test/foto-dano.jpg' },
          { file_type: 'audio', data_url: 'https://cdn.chatwoot.test/nota-de-voz.ogg' }
        ]
      )
    end

    it 'un mensaje solo con foto (sin texto) SI hace que el agente responda, con las imagenes para el OCR' do
      expect { described_class.new(solo_imagen_payload).process }
        .to have_enqueued_job(Helic3::ProcessConversationJob)
        .with(account_id: 1, conversation_id: 7, content: '',
              imagenes: ['https://cdn.chatwoot.test/foto-dano.jpg'], hay_adjuntos: true)
    end

    it 'un mensaje solo con foto TAMBIEN encola la vinculacion de evidencias' do
      expect { described_class.new(solo_imagen_payload).process }
        .to have_enqueued_job(Helic3::VincularEvidenciasJob).with(account_id: 1, conversation_id: 7)
    end

    it 'un mensaje con texto Y adjuntos encola las dos cosas' do
      con_adjunto = incoming_payload.merge(attachments: [{ file_type: 'image', data_url: 'https://x.test/foto.png' }])

      expect { described_class.new(con_adjunto).process }
        .to have_enqueued_job(Helic3::ProcessConversationJob).and have_enqueued_job(Helic3::VincularEvidenciasJob)
    end

    it 'un mensaje sin texto y sin adjuntos se ignora por completo' do
      vacio = incoming_payload.merge(content: '')

      expect { described_class.new(vacio).process }.not_to have_enqueued_job(Helic3::ProcessConversationJob)
      expect { described_class.new(vacio).process }.not_to have_enqueued_job(Helic3::VincularEvidenciasJob)
    end

    # B3 (revision de Jhan, 23-sep): un adjunto que NO es imagen (nota de voz,
    # PDF, ubicacion), sin texto, tambien debe activar el respaldo -- antes se
    # invocaba al runner con una cadena vacia.
    it 'un mensaje SOLO con un adjunto que no es imagen (nota de voz) tambien hace que el agente responda' do
      solo_audio = incoming_payload.merge(
        content: '', attachments: [{ file_type: 'audio', data_url: 'https://cdn.chatwoot.test/nota.ogg' }]
      )

      expect { described_class.new(solo_audio).process }
        .to have_enqueued_job(Helic3::ProcessConversationJob)
        .with(account_id: 1, conversation_id: 7, content: '', imagenes: [], hay_adjuntos: true)
    end

    # AGT-09: un HEIC/HEIF enviado como DOCUMENTO entra con file_type 'file' (WhatsApp lo marca
    # asi), pero sigue siendo una foto para el lector. Se deja pasar por su content_type.
    it 'un HEIC enviado como documento (file_type file) entra como imagen para el lector' do
      heic_doc = incoming_payload.merge(
        content: '',
        attachments: [{ file_type: 'file', content_type: 'image/heic', data_url: 'https://x.test/foto.heic' }]
      )

      expect { described_class.new(heic_doc).process }
        .to have_enqueued_job(Helic3::ProcessConversationJob)
        .with(account_id: 1, conversation_id: 7, content: '', imagenes: ['https://x.test/foto.heic'], hay_adjuntos: true)
    end

    it 'un PDF enviado como documento NO entra como imagen' do
      pdf_doc = incoming_payload.merge(
        content: '',
        attachments: [{ file_type: 'file', content_type: 'application/pdf', data_url: 'https://x.test/factura.pdf' }]
      )

      expect { described_class.new(pdf_doc).process }
        .to have_enqueued_job(Helic3::ProcessConversationJob)
        .with(account_id: 1, conversation_id: 7, content: '', imagenes: [], hay_adjuntos: true)
    end
  end
end
