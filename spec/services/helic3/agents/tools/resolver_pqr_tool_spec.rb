# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Agents::Tools::ResolverPqrTool do
  subject(:tool) { described_class.new }

  let(:account) { create(:account) }
  let(:chatwoot) { instance_double(Helic3::ChatwootClient) }
  let(:conversation) { create(:conversation, account: account) }
  let(:tool_context) do
    Agents::ToolContext.new(run_context: Agents::RunContext.new(
      { account_id: account.id,
        state: { conversation_id: conversation.display_id, chatwoot_client: chatwoot } }
    ))
  end

  let(:ticket) { create(:ticket, account: account) }

  before do
    Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Solucionado', codigo: 'solucionado',
                                       detiene_reloj: true)
    Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Resuelta con información',
                                        codigo: 'resuelta_info', cierra_pqr: true)
    allow(chatwoot).to receive(:create_message)
  end

  def resolver(**argumentos)
    tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                               resultado_codigo: 'resuelta_info', **argumentos)
  end

  it 'resuelve el expediente: aplica el resultado y detiene el reloj' do
    resolver

    expect(ticket.reload.resultado.codigo).to eq('resuelta_info')
    expect(ticket).to be_reloj_detenido
  end

  it 'deja nota privada con el resultado' do
    expect(chatwoot).to receive(:create_message)
      .with(conversation.display_id, content: a_string_matching(/Resuelta con información/), message_type: 'activity')

    resolver
  end

  it 'en modo propone (default), la salida NO entrega numero de radicado al cliente' do
    salida = resolver
    expect(salida).to include('pendiente de confirmacion')
  end

  it 'un resultado_codigo inexistente devuelve la lista vigente y no resuelve' do
    salida = tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                        resultado_codigo: 'inventado')

    expect(salida).to include('resuelta_info')
    expect(ticket.reload.resultado).to be_nil
  end

  it 'un ticket inexistente responde legible sin reventar' do
    salida = tool.perform(tool_context, ticket_display_id: '99999', resultado_codigo: 'resuelta_info')
    expect(salida).to include('No existe el expediente')
  end

  describe 'resultado que requiere aprobacion humana' do
    before do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'No procede garantía',
                                          codigo: 'garantia_negada', cierra_pqr: true,
                                          aprobacion_humana: true)
    end

    it 'no aplica el resultado y no adelanta una negativa al cliente' do
      salida = tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                          resultado_codigo: 'garantia_negada')

      expect(ticket.reload.resultado_id).to be_nil
      expect(ticket).not_to be_reloj_detenido
      expect(salida).to include('revision')
      expect(salida).not_to include('No procede')
    end
  end

  # RES-01 (seguridad): con el candado, procede_garantia tambien exige persona. El
  # agente lo PROPONE; aunque pase ciudad y producto, no abre la garantia ni cierra
  # la PQR. Blinda el camino tool -> Resolver contra una regresion que lo saltee.
  describe 'procede_garantia con aprobacion humana (RES-01)' do
    before do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                          codigo: 'procede_garantia', cierra_pqr: true,
                                          abre_garantia: true, aprobacion_humana: true)
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Manizales', codigo: 'manizales',
                                                tecnico_propio: true, origen_ruta: 'visita_tecnica')
    end

    it 'no abre la garantia ni cierra la PQR: la propone para revision humana' do
      salida = tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                          resultado_codigo: 'procede_garantia',
                                          ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')

      expect(ticket.reload.garantia).to be_nil
      expect(ticket.resultado_id).to be_nil
      expect(ticket).not_to be_reloj_detenido
      expect(salida).to include('revision')
    end

    # Menores (review de Jhan): como aun no se aplica, la nota del operador dice "Propuesta"
    # (no "Resolución") y lleva el código del ticket para identificar el caso.
    it 'deja la nota como Propuesta del agente con el código del ticket, no como Resolución' do
      expect(chatwoot).to receive(:create_message)
        .with(conversation.display_id,
              content: a_string_matching(/Propuesta del agente.*#{Regexp.escape(ticket.ticket_number)}/),
              message_type: 'activity')

      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                 resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')
    end
  end

  describe 'resultado que abre garantia' do
    let(:visita) do
      Helic3::Catalogo::ProcesoGarantia.find_by(account: account, codigo: 'visita_tecnica')
    end

    before do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                          codigo: 'procede_garantia', cierra_pqr: true,
                                          abre_garantia: true)
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica',
                                                codigo: 'visita_tecnica', posicion: 0)
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Manizales', codigo: 'manizales',
                                                tecnico_propio: true, origen_ruta: 'visita_tecnica')
      Helic3::Catalogo::MotivoGarantia.create!(account: account, nombre: 'Calidad del producto',
                                               codigo: 'calidad_producto')
      Helic3::Catalogo::DetalleTipificado.create!(account: account, nombre: 'Chapilla levantada',
                                                  codigo: 'chapilla_levantada')
    end

    it 'radica la garantia con la ciudad y el producto dados' do
      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                 resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')

      garantia = ticket.reload.garantia
      expect(garantia).to be_present
      expect(garantia.items.first.producto_nombre).to eq('Sofá Modular')
      expect(garantia.items.first.proceso).to eq(visita)
    end

    # #3 (review de Jhan): con la marca aprobacion_humana APAGADA la tool abre la garantia y
    # le dice al agente que responda el DESENLACE, no que lo mande a revision. Es el contraste
    # con el candado (aprobacion_humana: true), que si deja la salida "en revision".
    it 'con la marca de aprobacion humana apagada, la salida responde el desenlace y NO manda a revision' do
      salida = tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                          resultado_codigo: 'procede_garantia',
                                          ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')

      expect(ticket.reload.garantia).to be_present
      expect(salida).not_to include('revision')
    end

    # ERP-16 (C3): con productos de la factura en la ficha, la garantia abre un item por cada uno
    # (igual que el formulario) y no exige ni usa el producto que mande el modelo.
    it 'con productos de la factura en la ficha, abre un item por cada uno con la clasificacion' do
      Helic3::TicketDato.create!(account: account, ticket: ticket, productos: [
                                   { 'nombre' => 'Puerta Milano', 'referencia' => 'MIL-200', 'fuente' => 'erp' },
                                   { 'nombre' => 'Cerradura Premium', 'referencia' => 'CER-050', 'fuente' => 'erp' }
                                 ])

      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s, resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', motivo_garantia_codigo: 'calidad_producto')

      items = ticket.reload.garantia.items.order(:id)
      expect(items.map { |i| [i.producto_nombre, i.producto_referencia] })
        .to eq([['Puerta Milano', 'MIL-200'], ['Cerradura Premium', 'CER-050']])
      expect(items.map { |i| i.motivo_garantia.codigo }).to all(eq('calidad_producto'))
    end

    it 'con productos en la ficha, ignora el producto_nombre del modelo como item' do
      Helic3::TicketDato.create!(account: account, ticket: ticket, productos: [
                                   { 'nombre' => 'Puerta Milano', 'referencia' => 'MIL-200', 'fuente' => 'erp' }
                                 ])

      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s, resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', producto_nombre: 'puerta')

      expect(ticket.reload.garantia.items.pluck(:producto_nombre)).to eq(['Puerta Milano'])
    end

    it 'guarda el producto que dedujo el agente en la ficha con fuente ia (DAT-01)' do
      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                 resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')

      datos = ticket.reload.datos
      expect(datos.producto_nombre).to eq('Sofá Modular')
      expect(datos.fuentes['producto_nombre']).to eq('ia')
    end

    it 'no pisa el producto que el operador ya habia corregido a mano' do
      Helic3::Casos::RegistrarDatos.new(ticket: ticket, campos: { producto_nombre: 'Sofá corregido' },
                                        fuente: :humano).call

      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                 resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')

      expect(ticket.reload.datos.producto_nombre).to eq('Sofá corregido')
    end

    it 'una ciudad invalida NO crea garantia y devuelve la lista de ciudades vigentes' do
      salida = nil
      expect do
        salida = tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                            resultado_codigo: 'procede_garantia',
                                            ciudad_codigo: 'ciudad_inventada', producto_nombre: 'Sofá')
      end.not_to change(Helic3::Garantia, :count)

      expect(ticket.reload.resultado).to be_nil
      expect(salida).to include('manizales')
    end

    it 'clasifica la garantia con el motivo y el detalle dados por el agente' do
      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                 resultado_codigo: 'procede_garantia', ciudad_codigo: 'manizales',
                                 producto_nombre: 'Sofá Modular', producto_referencia: 'REF-9',
                                 motivo_garantia_codigo: 'calidad_producto',
                                 detalle_tipificado_codigo: 'chapilla_levantada')

      item = ticket.reload.garantia.items.first
      expect(item.motivo_garantia.codigo).to eq('calidad_producto')
      expect(item.detalle_tipificado.codigo).to eq('chapilla_levantada')
      expect(item.producto_referencia).to eq('REF-9')
      # el detalle tambien queda en la ficha con fuente ia (DAT-01)
      expect(ticket.datos.detalle_tipificado.codigo).to eq('chapilla_levantada')
      expect(ticket.datos.fuentes['detalle_tipificado_id']).to eq('ia')
    end

    it 'un detalle_tipificado invalido NO crea garantia y devuelve la lista vigente' do
      salida = nil
      expect do
        salida = tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                            resultado_codigo: 'procede_garantia', ciudad_codigo: 'manizales',
                                            producto_nombre: 'Sofá', detalle_tipificado_codigo: 'inventado')
      end.not_to change(Helic3::Garantia, :count)

      expect(salida).to include('chapilla_levantada')
    end
  end

  # Candado (#223): el servicio Resolver ya no re-resuelve una PQR decidida, pero la tool
  # no se enteraba: seguía dejando la nota «Propuesta del agente» y respondiendo «en revisión»
  # aunque la garantía ya estuviera abierta (o negada). La tool corta antes y avisa que el
  # equipo ya decidió, sin anunciar un desenlace al cliente.
  describe 'candado (#223): el caso ya fue decidido por una persona' do
    before do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                          codigo: 'procede_garantia', cierra_pqr: true,
                                          abre_garantia: true, aprobacion_humana: true)
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Manizales', codigo: 'manizales',
                                                tecnico_propio: true, origen_ruta: 'visita_tecnica')
    end

    def proponer_garantia
      tool.perform(tool_context, ticket_display_id: ticket.display_id.to_s,
                                 resultado_codigo: 'procede_garantia',
                                 ciudad_codigo: 'manizales', producto_nombre: 'Sofá Modular')
    end

    it 'si una persona ya respondió la PQR, no deja nota de propuesta ni dice que está en revisión' do
      ticket.responder! # una persona ya cerró el caso (p. ej. «No procede»)
      expect(chatwoot).not_to receive(:create_message)

      salida = proponer_garantia

      expect(salida).not_to include('revision')
      expect(salida).to include('ya tomó una decisión')
      expect(ticket.reload.pqrs_metadata).not_to have_key('resultado_propuesto_id')
    end

    it 'si ya hay una garantía abierta, tampoco propone ni manda a revisión' do
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica',
                                                codigo: 'visita_tecnica', posicion: 0)
      Helic3::Casos::Resolver.new(
        ticket: ticket,
        resultado: Helic3::Catalogo::Resultado.find_by(account: account, codigo: 'procede_garantia'),
        garantia: { cobertura_ciudad: Helic3::Catalogo::CoberturaCiudad.find_by(account: account, codigo: 'manizales'),
                    items: [{ producto_nombre: 'Sofá' }] }
      ).call
      expect(ticket.reload.garantia).to be_present
      expect(chatwoot).not_to receive(:create_message)

      salida = proponer_garantia

      expect(salida).not_to include('revision')
      expect(salida).to include('ya tomó una decisión')
    end
  end
end
