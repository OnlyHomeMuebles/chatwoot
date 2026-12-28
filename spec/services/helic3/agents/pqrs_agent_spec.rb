# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Agents::PqrsAgent do
  subject(:agent) { described_class.build(model: 'gpt-4.1-mini') }

  it 'se construye como el especialista de PQRS y garantías' do
    expect(agent.name).to eq('agente_pqrs')
    expect(agent.model).to eq('gpt-4.1-mini')
  end

  describe 'instrucciones base' do
    it 'delimitan su responsabilidad a la gestión postventa' do
      expect(described_class::INSTRUCTIONS).to match(/postventa/i)
      expect(described_class::INSTRUCTIONS).to match(/garantía/i)
    end

    it 'prioriza dar siempre una solución concreta al cliente' do
      expect(described_class::INSTRUCTIONS).to match(/siempre una solución/i)
    end

    it 'no tiene ningun plazo quemado en el codigo fuente (criterio grep de AGT-02)' do
      # el criterio aplica al ARCHIVO del agente; PoliticasEstaticas (que las
      # instrucciones interpolan) esta en revision aparte y no se toca aqui
      fuente = Rails.root.join('app/services/helic3/agents/pqrs_agent.rb').read
      expect(fuente).not_to match(/[0-9]+ *(a [0-9]+ )?(días|dias|años|anos|meses)/)
    end

    it 'indica usar la herramienta de radicacion y entregar solo el numero que ella devuelva' do
      expect(described_class::INSTRUCTIONS).to match(/radicar_pqr/)
      expect(described_class::INSTRUCTIONS).to match(/solo entregas el que la herramienta/i)
    end

    # Bug 22-dic: la compuerta RadicarAutomaticoJob radica el expediente sola en el primer
    # turno (sin datos); el agente, que no sabia de esa compuerta, posponia el sellado "hasta
    # las fotos" y los datos quedaban en Pendiente. El prompt debe desacoplar el sellado de
    # radicar y de las fotos: guardar EN CUANTO el cliente confirme, ANTES de pedir las fotos.
    it 'desacopla el sellado de datos de radicar y de las fotos (compuerta automatica)' do
      expect(described_class::INSTRUCTIONS).to match(/ya est[eé]\s+radicado/i)
      expect(described_class::INSTRUCTIONS).to match(/antes de[\s\S]{0,25}fotos/i)
      expect(described_class::INSTRUCTIONS).to match(/registrar_datos_cliente/)
    end

    # Pieza B + #3 (review de Jhan): el agente registra el resultado de garantia con
    # resolver_pqr sin juzgar la procedencia, y le responde al cliente SEGUN lo que la
    # herramienta devuelva. La tool ya es condicional: si la marca aprobacion_humana del
    # catalogo esta apagada abre la garantia y entrega el desenlace; si esta encendida lo
    # deja en revision. El prompt NO debe asumir siempre revision.
    it 'le pide registrar la garantía sin juzgar y responder según lo que devuelve la tool (Pieza B + #3)' do
      expect(described_class::INSTRUCTIONS).to match(/APUNTA a garantía/i)
      expect(described_class::INSTRUCTIONS).to match(/no decides si la garantía procede/i)
      expect(described_class::INSTRUCTIONS).to match(/según lo que la herramienta te devuelva/i)
    end
  end

  describe 'herramientas registradas (AGT-02)' do
    it 'incluye la herramienta de radicacion junto a las existentes' do
      expect(agent.tools.map(&:class)).to include(
        Helic3::Agents::Tools::RadicarPqrTool,
        Helic3::Agents::Tools::HumanHandoffTool,
        Helic3::KnowledgeBaseSearchTool
      )
    end

    # ERP-06/T3: el prompt ya le pide al agente usar consultar_cliente_erp, pero en
    # modo clases (agentes_desde_bd = false, el default) la herramienta nunca llegaba
    # a la lista -- el agente recibia la instruccion y no tenia con que cumplirla.
    it 'incluye ConsultarClienteErpTool' do
      expect(agent.tools.map(&:class)).to include(Helic3::Agents::Tools::ConsultarClienteErpTool)
    end
  end

  describe 'instrucciones sobre fotos adjuntas (AGT-08)' do
    it 'le prohibe inventar que vio algo en la foto que no venga del texto leido' do
      expect(described_class::INSTRUCTIONS).to match(/NUNCA digas que revisaste, viste o/i)
    end
  end

  describe 'texto de la foto inyectado en el contexto (AGT-08)' do
    it 'inyecta el texto que ya leyo el OCR, sin que el modelo tenga que pedirlo' do
      prompt = agent.get_system_prompt(
        Agents::RunContext.new({ state: { texto_imagenes: 'Factura N.° 8821' } })
      )

      expect(prompt).to include('Contexto de la conversación')
      expect(prompt).to include('Texto leído automáticamente de la foto')
      expect(prompt).to include('Factura N.° 8821')
    end

    it 'avisa que la foto no tenia texto legible cuando el OCR no encontro nada' do
      prompt = agent.get_system_prompt(
        Agents::RunContext.new({ state: { imagenes: ['https://cdn.chatwoot.test/silla.jpg'], texto_imagenes: nil } })
      )

      expect(prompt).to match(/no se encontró texto legible/i)
    end

    it 'da un mensaje honesto (no "sin texto") cuando el OCR de respaldo esta caido (AGT-09)' do
      prompt = agent.get_system_prompt(
        Agents::RunContext.new({ state: { imagenes: ['https://cdn.chatwoot.test/factura.jpg'],
                                          texto_imagenes: nil, ocr_disponible: false } })
      )

      expect(prompt).to match(/no se pudo leer automáticamente/i)
      expect(prompt).to match(/número de factura/i)
      expect(prompt).not_to match(/no se encontró texto legible/i)
    end

    it 'no menciona fotos si no llego ninguna imagen' do
      prompt = agent.get_system_prompt(Agents::RunContext.new({ state: {} }))

      expect(prompt).not_to include('Texto leído automáticamente')
      expect(prompt).not_to include('no se encontró texto legible')
    end
  end

  describe 'seccion operativa leida del catalogo (AGT-02)' do
    let(:account) { create(:account) }

    before do
      { 'visita_tecnica' => 8, 'recoleccion' => 15, 'cambio_producto' => 20 }
        .each_with_index do |(codigo, plazo), indice|
        Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: codigo.humanize,
                                                  codigo: codigo, plazo_dias_habiles: plazo,
                                                  posicion: indice)
      end
      { 'amparo_garantia' => %w[12 meses], 'plazo_respuesta_pqr' => %w[15 dias_habiles],
        'plazo_retracto' => %w[5 dias_habiles] }.each do |clave, (valor, unidad)|
        Helic3::Catalogo::Parametro.create!(account: account, clave: clave, valor: valor, unidad: unidad)
      end
      Helic3::Catalogo::Tipo.create!(account: account, nombre: 'Reclamo', codigo: 'reclamo',
                                     plazo_dias_habiles: 15)
      categoria = Helic3::Catalogo::Categoria.create!(account: account, nombre: 'Garantía',
                                                      codigo: 'garantia')
      Helic3::Catalogo::MotivoPqr.create!(account: account, nombre: 'Garantía de producto',
                                          codigo: 'garantia_producto', categoria: categoria)
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Resuelta con información',
                                          codigo: 'resuelta_info', cierra_pqr: true)
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Manizales', codigo: 'manizales',
                                                tecnico_propio: true, origen_ruta: 'visita_tecnica')
    end

    def prompt
      agent.get_system_prompt(Agents::RunContext.new({ account_id: account.id }))
    end

    it 'inyecta los plazos reales del catalogo: 8 de visita, 15 de recoleccion, 12 meses de amparo' do
      expect(prompt).to include('Visita técnica: 8 días hábiles')
      expect(prompt).to include('Recolección: 15 días hábiles')
      expect(prompt).to include('Amparo de la garantía: 12 meses')
    end

    it 'cambiar el plazo en el catalogo cambia las instrucciones, sin tocar codigo' do
      Helic3::Catalogo::ProcesoGarantia.find_by(account: account, codigo: 'visita_tecnica')
                                       .update!(plazo_dias_habiles: 9)

      expect(prompt).to include('Visita técnica: 9 días hábiles')
    end

    it 'inyecta los codigos vigentes para la herramienta de radicacion' do
      expect(prompt).to include('tipo_codigo: reclamo')
      expect(prompt).to include('garantia_producto')
    end

    it 'inyecta los codigos vigentes para resolver_pqr, leidos del catalogo (AGT-03)' do
      expect(prompt).to include('resultado_codigo: resuelta_info')
      expect(prompt).to include('ciudad_codigo')
      expect(prompt).to include('manizales')
    end

    it 'un resultado nuevo en el catalogo aparece en el prompt sin tocar codigo' do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Trasladada', codigo: 'trasladada_otra_area')

      expect(prompt).to include('trasladada_otra_area')
    end
  end

  describe 'instrucciones dinámicas por contexto' do
    it 'inyecta el cliente y el número de orden cuando están en el contexto' do
      prompt = agent.get_system_prompt(
        Agents::RunContext.new({ state: { customer_name: 'Carlos Díaz', order_number: 'ORD-9988' } })
      )

      expect(prompt).to include('Contexto de la conversación')
      expect(prompt).to include('Carlos Díaz')
      expect(prompt).to include('ORD-9988')
    end

    it 'usa solo las instrucciones base cuando no hay contexto' do
      prompt = agent.get_system_prompt(Agents::RunContext.new({}))

      expect(prompt).to eq(described_class::INSTRUCTIONS)
    end
  end
end
