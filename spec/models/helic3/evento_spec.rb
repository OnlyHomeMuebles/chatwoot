# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Evento do
  let(:account) { create(:account) }
  let(:ticket) { create(:ticket, account: account) }
  let(:actor) { create(:user, account: account) }

  describe '.registrar!' do
    it 'persiste el evento con actor, origen y payload; la cuenta sale del ticket' do
      evento = described_class.registrar!(ticket: ticket, tipo: 'radicada', origen: :humano,
                                          actor: actor, payload: { 'motivo' => 'garantia_producto' })

      expect(evento).to have_attributes(tipo: 'radicada', origen: 'humano', actor: actor, account: account)
      expect(evento.payload).to include('motivo' => 'garantia_producto')
      expect(ticket.reload.eventos).to include(evento)
    end

    it 'guarda una instantanea del nombre del actor en el payload (N1)' do
      evento = described_class.registrar!(ticket: ticket, tipo: 'radicada', origen: :humano, actor: actor)

      expect(evento.reload.payload['actor_nombre']).to eq(actor.name)
    end

    it 'no agrega actor_nombre cuando lo hace el agente (sin User)' do
      evento = described_class.registrar!(ticket: ticket, tipo: 'radicada', origen: :agente)

      expect(evento.reload.payload.keys).not_to include('actor_nombre')
    end

    # N1: borrar un agente en Chatwoot no debe reventar la bitacora. La FK es
    # on_delete: :nullify; se borra a nivel BD (delete_all) para probar la restriccion
    # sin depender de los callbacks de destroy de User.
    it 'anula actor_id (no revienta) al borrar el User, conservando el nombre en payload' do
      evento = described_class.registrar!(ticket: ticket, tipo: 'radicada', origen: :humano, actor: actor)
      nombre = actor.name

      expect { User.where(id: actor.id).delete_all }.not_to raise_error
      expect(evento.reload.actor_id).to be_nil
      expect(evento.payload['actor_nombre']).to eq(nombre)
    end

    it 'rechaza un tipo fuera de la lista cerrada' do
      expect { described_class.registrar!(ticket: ticket, tipo: 'inventado', origen: :humano) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end

    it 'rechaza un origen que no sea humano ni agente' do
      expect { described_class.registrar!(ticket: ticket, tipo: 'radicada', origen: :marciano) }
        .to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  describe 'integracion con Resolver' do
    let(:resultado) do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Resuelta con información',
                                          codigo: 'resuelta_info', cierra_pqr: true)
    end

    before do
      Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Solucionado', codigo: 'solucionado',
                                         detiene_reloj: true)
    end

    it 'registra resultado_aplicado y respondida al resolver, con el actor' do
      Helic3::Casos::Resolver.new(ticket: ticket, resultado: resultado, actor: actor, origen: :humano).call

      tipos = ticket.reload.eventos.pluck(:tipo)
      expect(tipos).to include('resultado_aplicado', 'respondida')
      expect(ticket.eventos.find_by(tipo: 'resultado_aplicado').actor).to eq(actor)
    end

    it 'no duplica eventos al resolver dos veces (idempotente)' do
      2.times { Helic3::Casos::Resolver.new(ticket: ticket, resultado: resultado, origen: :humano).call }

      expect(ticket.reload.eventos.where(tipo: 'resultado_aplicado').count).to eq(1)
      expect(ticket.eventos.where(tipo: 'respondida').count).to eq(1)
    end

    it 'registra solo resultado_propuesto cuando el agente propone algo que exige aprobacion' do
      pendiente = Helic3::Catalogo::Resultado.create!(account: account, nombre: 'No procede garantía',
                                                      codigo: 'no_procede', cierra_pqr: true,
                                                      aprobacion_humana: true)

      Helic3::Casos::Resolver.new(ticket: ticket, resultado: pendiente, origen: :agente).call

      expect(ticket.reload.eventos.pluck(:tipo)).to eq(['resultado_propuesto'])
    end
  end

  describe 'integracion con la apertura de garantia' do
    let(:procede) do
      Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía',
                                          codigo: 'procede_garantia', cierra_pqr: true, abre_garantia: true)
    end

    before do
      Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Solucionado', codigo: 'solucionado',
                                         detiene_reloj: true)
      Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Visita técnica',
                                                codigo: 'visita_tecnica', posicion: 0)
      Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Manizales', codigo: 'manizales',
                                                tecnico_propio: true, origen_ruta: 'visita_tecnica')
    end

    it 'registra garantia_abierta apuntando a la garantia creada' do
      ciudad = Helic3::Catalogo::CoberturaCiudad.find_by(account: account, codigo: 'manizales')
      Helic3::Casos::Resolver.new(ticket: ticket, resultado: procede, origen: :agente,
                                  garantia: { cobertura_ciudad: ciudad,
                                              items: [{ producto_nombre: 'Sofá' }] }).call

      evento = ticket.reload.eventos.find_by(tipo: 'garantia_abierta')
      expect(evento).to be_present
      expect(evento.garantia).to eq(ticket.garantia)
    end
  end

  describe 'integracion con Radicar' do
    it 'registra radicada con el creator como actor' do
      Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Nuevo', codigo: 'nuevo', inicial: true)
      tipo = Helic3::Catalogo::Tipo.create!(account: account, nombre: 'Reclamo', codigo: 'reclamo',
                                            plazo_dias_habiles: 15)

      nuevo = Helic3::Casos::Radicar.new(account: account, titulo: 'Sofá con falla',
                                         tipo: tipo, creator: actor, origen: :humano).call

      evento = nuevo.eventos.find_by(tipo: 'radicada')
      expect(evento).to be_present
      expect(evento).to have_attributes(actor: actor, origen: 'humano')
    end
  end

  # COR-06 (T3): el evento es el unico enganche del correo al cliente.
  describe 'aviso al cliente (COR-06)' do
    it 'encola el aviso al confirmarse para los cambios de estado' do
      %w[respondida etapa_cambiada garantia_abierta proceso_avanzado].each do |tipo|
        evento = nil
        expect { evento = described_class.registrar!(ticket: ticket, tipo: tipo, origen: :humano) }
          .to have_enqueued_job(Helic3::NotificarClienteJob)
        expect(Helic3::NotificarClienteJob).to have_been_enqueued.with(evento.id)
      end
    end

    it 'el cierre de la garantia se encola con espera, para salir despues del correo del proceso' do
      expect { described_class.registrar!(ticket: ticket, tipo: 'garantia_finalizada', origen: :humano) }
        .to have_enqueued_job(Helic3::NotificarClienteJob).at(a_value_within(2.seconds).of(30.seconds.from_now))
    end

    it 'no encola nada para los eventos que no son cambios de estado' do
      expect do
        %w[radicada clasificada formato_generado correo_enviado correo_no_enviado].each do |tipo|
          described_class.registrar!(ticket: ticket, tipo: tipo, origen: :humano)
        end
      end.not_to have_enqueued_job(Helic3::NotificarClienteJob)
    end

    it 'no encola nada si la transaccion se revierte' do
      expect do
        ActiveRecord::Base.transaction do
          described_class.registrar!(ticket: ticket, tipo: 'respondida', origen: :humano)
          raise ActiveRecord::Rollback
        end
      end.not_to have_enqueued_job(Helic3::NotificarClienteJob)
    end
  end
end
