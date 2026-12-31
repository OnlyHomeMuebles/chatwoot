# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Casos::Resolver do
  let(:account) { create(:account) }

  # la etapa que detiene el reloj: responder! la busca con find_by!
  let!(:respondida) do
    Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Respondida', codigo: 'respondida',
                                       detiene_reloj: true)
  end

  # resultados con distintas marcas del catalogo
  let(:con_info) do
    Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Resuelta con información',
                                        codigo: 'resuelta_info', cierra_pqr: true)
  end
  let(:trasladada) do
    Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Trasladada a otra área',
                                        codigo: 'trasladada_otra_area', cierra_pqr: false)
  end
  let(:garantia_negada) do
    Helic3::Catalogo::Resultado.create!(account: account, nombre: 'No procede garantía',
                                        codigo: 'garantia_negada', cierra_pqr: true,
                                        aprobacion_humana: true)
  end

  let(:ticket) { create(:ticket, account: account) }

  def resolver(resultado:, origen: :humano)
    described_class.new(ticket: ticket, resultado: resultado, origen: origen).call
  end

  describe 'un resultado que cierra la PQR' do
    it 'sella respondida_at, deja la etapa que detiene el reloj y lo marca detenido' do
      resolver(resultado: con_info)

      expect(ticket.respondida_at).to be_present
      expect(ticket.etapa).to eq(respondida)
      expect(ticket).to be_reloj_detenido
      expect(ticket.resultado).to eq(con_info)
    end
  end

  describe 'un resultado que NO cierra la PQR' do
    it 'no detiene el reloj ni sella respondida_at, pero si asigna el resultado' do
      resolver(resultado: trasladada)

      expect(ticket.respondida_at).to be_nil
      expect(ticket).not_to be_reloj_detenido
      expect(ticket.resultado).to eq(trasladada)
    end
  end

  describe 'aprobacion humana propuesta por el agente' do
    it 'no aplica el resultado, guarda la propuesta y deja el reloj corriendo' do
      resolver(resultado: garantia_negada, origen: :agente)

      expect(ticket.resultado_id).to be_nil
      expect(ticket.respondida_at).to be_nil
      expect(ticket).not_to be_reloj_detenido
      expect(ticket.pqrs_metadata['resultado_propuesto_id']).to eq(garantia_negada.id)
    end
  end

  describe 'aprobacion humana aplicada por un humano' do
    it 'si aplica el resultado y detiene el reloj' do
      resolver(resultado: garantia_negada, origen: :humano)

      expect(ticket.resultado).to eq(garantia_negada)
      expect(ticket).to be_reloj_detenido
    end

    it 'limpia una propuesta que el agente habia dejado antes' do
      resolver(resultado: garantia_negada, origen: :agente) # el agente propone
      resolver(resultado: garantia_negada, origen: :humano) # el humano aprueba

      expect(ticket.pqrs_metadata).not_to have_key('resultado_propuesto_id')
    end
  end

  # COR-06: el correo de apertura usa el proceso con el que nacio cada producto.
  describe 'un resultado que abre garantia' do
    let(:procede) do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía', codigo: 'procede_garantia',
                                          cierra_pqr: true, abre_garantia: true)
    end
    let!(:recoleccion) do
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección', codigo: 'recoleccion', posicion: 1)
    end
    let(:bogota) do
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Bogotá', codigo: 'bogota',
                                                tecnico_propio: false, origen_ruta: 'recoleccion')
    end

    it 'registra garantia_abierta con los procesos iniciales de cada producto' do
      described_class.new(ticket: ticket, resultado: procede,
                          garantia: { cobertura_ciudad: bogota,
                                      items: [{ producto_nombre: 'Sofá' }, { producto_nombre: 'Silla' }] }).call

      evento = ticket.eventos.find_by!(tipo: 'garantia_abierta')
      iniciales = ticket.garantia.items.order(:id).map { |item| { 'item_id' => item.id, 'proceso_id' => recoleccion.id } }
      expect(evento.payload['procesos_iniciales']).to eq(iniciales)
    end
  end

  describe 'idempotencia' do
    it 'resolver dos veces no cambia respondida_at' do
      resolver(resultado: con_info)
      sello = ticket.respondida_at

      resolver(resultado: con_info)
      expect(ticket.reload.respondida_at).to eq(sello)
    end
  end

  # fuente de la cola de decisiones (DEC-01)
  describe '.con_decision_pendiente' do
    it 'incluye el expediente con propuesta del agente y excluye el resuelto' do
      pendiente = create(:ticket, account: account)
      resuelto = create(:ticket, account: account)
      described_class.new(ticket: pendiente, resultado: garantia_negada, origen: :agente).call
      described_class.new(ticket: resuelto, resultado: con_info, origen: :humano).call

      expect(Helic3::Ticket.con_decision_pendiente).to include(pendiente)
      expect(Helic3::Ticket.con_decision_pendiente).not_to include(resuelto)
    end
  end

  # El candado del #223: una PQR ya resuelta no debe volver a Decisiones porque el
  # agente proponga otra vez. Se apoya en hechos del expediente (respondida / con
  # garantia), no en el codigo del resultado.
  describe 'candado: una PQR ya resuelta no admite una nueva propuesta del agente' do
    it 'no guarda propuesta si una persona ya respondio la PQR (p. ej. «No procede»)' do
      resolver(resultado: garantia_negada, origen: :humano) # el humano decide: No procede
      expect(ticket.respondida_at).to be_present

      resolver(resultado: garantia_negada, origen: :agente) # el agente intenta re-proponer

      expect(ticket.pqrs_metadata).not_to have_key('resultado_propuesto_id')
      expect(Helic3::Ticket.con_decision_pendiente).not_to include(ticket)
    end

    it 'no guarda propuesta si el expediente ya tiene garantia' do
      procede = Helic3::Catalogo::Resultado.create!(
        account: account, nombre: 'Procede garantía', codigo: 'procede_garantia',
        cierra_pqr: true, abre_garantia: true
      )
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección',
                                                codigo: 'recoleccion', posicion: 1)
      bogota = Helic3::Catalogo::CoberturaCiudad.create!(
        account: account, nombre: 'Bogotá', codigo: 'bogota',
        tecnico_propio: false, origen_ruta: 'recoleccion'
      )
      described_class.new(ticket: ticket, resultado: procede,
                          garantia: { cobertura_ciudad: bogota,
                                      items: [{ producto_nombre: 'Sofá' }] }).call
      expect(ticket.garantia).to be_present

      resolver(resultado: garantia_negada, origen: :agente) # el agente intenta proponer

      expect(ticket.pqrs_metadata).not_to have_key('resultado_propuesto_id')
    end
  end

  # E2E del #223 (costura propuesta -> aprobacion): el flujo que pidio Jhan a nivel
  # de la puerta unica. El "chat" (la tool del agente) esta cubierto en
  # resolver_pqr_tool_spec; aqui se une PROPONER (agente) + APROBAR (humano) hasta
  # la garantia abierta con su ciudad y su producto.
  describe 'flujo completo: el agente propone la garantía y una persona la aprueba' do
    let(:procede) do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                          codigo: 'procede_garantia', cierra_pqr: true,
                                          abre_garantia: true, aprobacion_humana: true)
    end
    let!(:recoleccion) do
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección',
                                                codigo: 'recoleccion', posicion: 1)
    end
    let(:bogota) do
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Bogotá', codigo: 'bogota',
                                                tecnico_propio: false, origen_ruta: 'recoleccion')
    end

    it 'propone sin abrir (entra a Decisiones) y al aprobarla con ciudad+producto abre la garantía' do
      # 1) el agente propone: no se aplica nada y el caso entra a la cola de Decisiones
      described_class.new(ticket: ticket, resultado: procede, origen: :agente).call
      expect(ticket.garantia).to be_nil
      expect(ticket.respondida_at).to be_nil
      expect(ticket.pqrs_metadata['resultado_propuesto_id']).to eq(procede.id)
      expect(Helic3::Ticket.con_decision_pendiente).to include(ticket)

      # 2) una persona aprueba con los datos de garantía (ciudad + producto)
      described_class.new(ticket: ticket, resultado: procede, origen: :humano,
                          garantia: { cobertura_ciudad: bogota,
                                      items: [{ producto_nombre: 'Sofá Modular' }] }).call

      ticket.reload
      expect(ticket.garantia).to be_present
      expect(ticket.garantia.items.first.producto_nombre).to eq('Sofá Modular')
      expect(ticket.garantia.items.first.proceso).to eq(recoleccion)
      expect(ticket).to be_reloj_detenido
      expect(ticket.pqrs_metadata).not_to have_key('resultado_propuesto_id')
      expect(Helic3::Ticket.con_decision_pendiente).not_to include(ticket)
    end
  end

  # Candado humano (#223 / revisión code-review): simétrico al del agente, pero
  # sobre el camino que APLICA. Una PQR ya respondida no se re-resuelve desde una
  # cola de Decisiones stale; si no, sobreescribir el resultado deja la garantía
  # abierta huérfana (contradicción: «No procede» con una garantía viva).
  describe 'candado humano: una PQR ya respondida no se re-resuelve desde una cola stale' do
    let(:procede) do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                          codigo: 'procede_garantia', cierra_pqr: true,
                                          abre_garantia: true)
    end
    let!(:recoleccion) do
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Recolección',
                                                codigo: 'recoleccion', posicion: 1)
    end
    let(:bogota) do
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Bogotá', codigo: 'bogota',
                                                tecnico_propio: false, origen_ruta: 'recoleccion')
    end

    it 'no sobreescribe el resultado ni deja la garantía huérfana' do
      # una persona resuelve «Procede» → garantía abierta y PQR respondida
      described_class.new(ticket: ticket, resultado: procede, origen: :humano,
                          garantia: { cobertura_ciudad: bogota,
                                      items: [{ producto_nombre: 'Sofá' }] }).call
      expect(ticket.reload.garantia).to be_present
      expect(ticket.resultado).to eq(procede)

      # otra persona, desde una cola de Decisiones stale, intenta «No procede»
      resolver(resultado: garantia_negada, origen: :humano)

      ticket.reload
      expect(ticket.resultado).to eq(procede) # el resultado no se sobreescribió
      expect(ticket.garantia).to be_present   # la garantía sigue viva (sin contradicción)
    end
  end
end
