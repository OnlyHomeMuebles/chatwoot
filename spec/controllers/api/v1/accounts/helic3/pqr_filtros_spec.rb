require 'rails_helper'

# BAN-05: filtros nuevos de la Bandeja de PQR. Cada uno filtra la tabla, sus
# metricas y Exportar; varios parametros se combinan con Y y varios valores de uno
# mismo con O. Cada caso incluye un expediente de otra cuenta que cumple el filtro
# y no debe aparecer.
RSpec.describe 'Helic3 Bandeja de PQR: filtros nuevos (BAN-05)', type: :request do
  let(:account) { create(:account) }
  let(:otra) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:motivo) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }
  let(:motivo_logistica) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'error_despacho_entrega') }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def radicar(**)
    Helic3::Casos::Radicar.new(account: account, titulo: 'Caso', motivo_pqr: motivo, origen: :humano, **).call
  end

  # Expediente de la otra cuenta, con su ficha.
  def ajeno(ticket_attrs = {}, **datos)
    ticket = Helic3::Ticket.create!(account: otra, title: 'Ajeno', **ticket_attrs)
    Helic3::TicketDato.create!(account: otra, ticket: ticket, **datos) if datos.any?
    ticket
  end

  def ficha(ticket, **)
    Helic3::TicketDato.find_or_initialize_by(ticket: ticket).update!(account: account, **)
    ticket
  end

  def get_pqr(query = {})
    get "/api/v1/accounts/#{account.id}/helic3/pqr", params: query, headers: agent.create_new_auth_token
  end

  def ids
    response.parsed_body['payload'].pluck('id')
  end

  describe 'caso' do
    it 'motivo_pqr_id: uno o varios (O), y nunca de otra cuenta' do
      garantia = radicar
      logistica = radicar(motivo_pqr: motivo_logistica)
      radicar(motivo_pqr: Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'informacion_general'))
      Helic3::Catalogo::SeederService.new(otra).sembrar!
      motivo_ajeno = Helic3::Catalogo::MotivoPqr.find_by!(account: otra, codigo: 'garantia_producto')
      ajeno({ motivo_pqr: motivo_ajeno })

      get_pqr(motivo_pqr_id: motivo.id)
      expect(ids).to eq([garantia.id])

      get_pqr(motivo_pqr_id: [motivo.id, motivo_logistica.id])
      expect(ids).to contain_exactly(garantia.id, logistica.id)

      get_pqr(motivo_pqr_id: motivo_ajeno.id)
      expect(ids).to be_empty
    end

    it 'detalle_tipificado_id: por la ficha del caso' do
      detalle = Helic3::Catalogo::DetalleTipificado.where(account: account).first
      con_detalle = ficha(radicar, detalle_tipificado_id: detalle.id)
      radicar
      Helic3::Catalogo::SeederService.new(otra).sembrar!
      detalle_ajeno = Helic3::Catalogo::DetalleTipificado.where(account: otra).first
      ajeno(detalle_tipificado_id: detalle_ajeno.id)

      get_pqr(detalle_tipificado_id: detalle.id)
      expect(ids).to eq([con_detalle.id])

      get_pqr(detalle_tipificado_id: detalle_ajeno.id)
      expect(ids).to be_empty
    end
  end

  describe 'personas' do
    it 'assignee_id=sin_asignar, combinado con un agente (O), y mine=true' do
      otro = create(:user, account: account, role: :agent)
      mio = radicar.tap { |t| t.update!(assignee: agent) }
      suyo = radicar.tap { |t| t.update!(assignee: otro) }
      libre = radicar
      ajeno

      get_pqr(assignee_id: 'sin_asignar')
      expect(ids).to eq([libre.id])

      get_pqr(assignee_id: [otro.id, 'sin_asignar'])
      expect(ids).to contain_exactly(suyo.id, libre.id)

      get_pqr(mine: true)
      expect(ids).to eq([mio.id])
    end
  end

  describe 'garantia' do
    it 'garantia_estado=con_garantia: en proceso o finalizada' do
      en_proceso = radicar.tap { |t| Helic3::Garantia.create!(account: account, ticket: t) }
      finalizada = radicar.tap { |t| Helic3::Garantia.create!(account: account, ticket: t, cerrada_at: Time.current) }
      radicar
      ajeno.tap { |t| Helic3::Garantia.create!(account: otra, ticket: t) }

      get_pqr(garantia_estado: 'con_garantia')

      expect(ids).to contain_exactly(en_proceso.id, finalizada.id)
    end
  end

  describe 'plazo' do
    # Jueves 8-ene-2026. El lunes 12 es festivo (Reyes, trasladado): con el umbral
    # sembrado de 3 dias habiles, el ultimo dia "pronto" es el miercoles 14.
    let(:jueves) { Time.find_zone!('America/Bogota').local(2026, 1, 8, 10) }

    def con_plazo(vence, respondida: nil)
      radicar.tap { |t| t.update!(plazo_respuesta_vence_at: vence, respondida_at: respondida) }
    end

    it 'vence_pronto cuenta dias habiles con festivos; en_plazo es lo que sigue' do
      travel_to(jueves) do
        zona = Time.find_zone!('America/Bogota')
        vencida = con_plazo(zona.local(2026, 1, 7, 17))
        miercoles = con_plazo(zona.local(2026, 1, 14, 17))
        jueves_siguiente = con_plazo(zona.local(2026, 1, 15, 9))
        ajeno({ plazo_respuesta_vence_at: zona.local(2026, 1, 14, 17) })

        get_pqr(plazo: 'vence_pronto')
        expect(ids).to eq([miercoles.id])

        get_pqr(plazo: 'en_plazo')
        expect(ids).to eq([jueves_siguiente.id])

        get_pqr(plazo: 'vencida')
        expect(ids).to eq([vencida.id])

        get_pqr(plazo: %w[vencida vence_pronto])
        expect(ids).to contain_exactly(vencida.id, miercoles.id)

        get_pqr(vencidas: true) # alias de la Bandeja del agente
        expect(ids).to eq([vencida.id])
      end
    end

    it 'sin el umbral sembrado, vence_pronto se ignora y en_plazo es todo lo que no vence' do
      travel_to(jueves) do
        Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'umbral_amarillo_pqr').destroy!
        pronto = con_plazo(2.days.from_now)

        get_pqr(plazo: 'vence_pronto')
        expect(ids).to eq([pronto.id])

        get_pqr(plazo: 'en_plazo')
        expect(ids).to eq([pronto.id])
      end
    end

    it 'respondida en plazo y fuera de plazo' do
      a_tiempo = con_plazo(2.days.ago, respondida: 3.days.ago)
      tarde = con_plazo(3.days.ago, respondida: 2.days.ago)
      con_plazo(2.days.from_now)
      ajeno({ plazo_respuesta_vence_at: 2.days.ago, respondida_at: 3.days.ago })

      get_pqr(plazo: 'respondida_en_plazo')
      expect(ids).to eq([a_tiempo.id])

      get_pqr(plazo: 'respondida_fuera_plazo')
      expect(ids).to eq([tarde.id])
    end

    it 'radicada_desde y radicada_hasta incluyen ambos dias en hora de Colombia' do
      zona = Time.find_zone!('America/Bogota')
      antes = radicar.tap { |t| t.update!(radicada_at: zona.local(2026, 3, 31, 23, 59)) }
      primero = radicar.tap { |t| t.update!(radicada_at: zona.local(2026, 4, 1, 0, 5)) }
      ultimo = radicar.tap { |t| t.update!(radicada_at: zona.local(2026, 4, 30, 23, 30)) } # ya es 1-may en UTC
      ajeno({ radicada_at: zona.local(2026, 4, 10, 12) })

      get_pqr(radicada_desde: '2026-04-01', radicada_hasta: '2026-04-30')
      expect(ids).to contain_exactly(primero.id, ultimo.id)

      get_pqr(radicada_hasta: '2026-03-31')
      expect(ids).to eq([antes.id])
    end

    it 'vence_desde y vence_hasta: la fecha limite de respuesta, ambos dias en hora de Colombia' do
      zona = Time.find_zone!('America/Bogota')
      vence = ->(hora) { radicar.tap { |t| t.update!(plazo_respuesta_vence_at: hora) } }
      antes = vence.call(zona.local(2026, 12, 9, 23, 59))
      primero = vence.call(zona.local(2026, 12, 10, 0, 0))
      ultimo = vence.call(zona.local(2026, 12, 15, 23, 59)) # ya es 16-dic en UTC
      vence.call(zona.local(2026, 12, 16, 0, 0))
      ajeno({ plazo_respuesta_vence_at: zona.local(2026, 12, 12, 12) })

      get_pqr(vence_desde: '2026-12-10', vence_hasta: '2026-12-15')
      expect(ids).to contain_exactly(primero.id, ultimo.id)

      get_pqr(vence_hasta: '2026-12-09')
      expect(ids).to eq([antes.id])
    end

    it 'vence_desde posterior a vence_hasta se lee al derecho (BAN-12)' do
      zona = Time.find_zone!('America/Bogota')
      vence = ->(hora) { radicar.tap { |t| t.update!(plazo_respuesta_vence_at: hora) } }
      dentro = vence.call(zona.local(2026, 12, 5, 12))
      vence.call(zona.local(2026, 12, 20, 12))

      get_pqr(vence_desde: '2026-12-15', vence_hasta: '2026-11-30')

      expect(ids).to eq([dentro.id])
    end
  end

  describe 'ubicacion y compra' do
    it 'ciudad: texto exacto sin distinguir mayusculas ni espacios; varias con O' do
      armenia = ficha(radicar, ciudad: 'Armenia ')
      pereira = ficha(radicar, ciudad: 'PEREIRA')
      ficha(radicar, ciudad: 'Armenia Quindío')
      ajeno(ciudad: 'Armenia')

      get_pqr(ciudad: 'armenia')
      expect(ids).to eq([armenia.id])

      get_pqr(ciudad: %w[Armenia Pereira])
      expect(ids).to contain_exactly(armenia.id, pereira.id)
    end

    it 'centro_operacion: por el nombre de la tienda' do
      neiva = ficha(radicar, centro_operacion_nombre: 'OM NEIVA SANTA LUCIA')
      ficha(radicar, centro_operacion_nombre: 'OM IBAGUE')
      ajeno(centro_operacion_nombre: 'OM NEIVA SANTA LUCIA')

      get_pqr(centro_operacion: 'om neiva  santa lucia')

      expect(ids).to eq([neiva.id])
    end

    it 'q: también por la cédula o la factura de la ficha, nunca de otra cuenta' do
      por_cedula = ficha(radicar, cedula: '80089010')
      por_factura = ficha(radicar, factura_numero: 'FV-8008')
      ficha(radicar, cedula: '12345')
      ajeno(cedula: '80089010')

      get_pqr(q: '8008')

      expect(ids).to contain_exactly(por_cedula.id, por_factura.id)
    end

    it 'ciudad=JAMUNDI trae también los casos escritos con tilde (BAN-12)' do
      con_tilde = ficha(radicar, ciudad: 'Jamundí')
      sin_tilde = ficha(radicar, ciudad: 'JAMUNDI')
      ficha(radicar, ciudad: 'Cali')

      get_pqr(ciudad: 'JAMUNDI')

      expect(ids).to contain_exactly(con_tilde.id, sin_tilde.id)
    end

    it 'q: el nombre y el titulo sin distinguir tildes (BAN-12)' do
      maria = radicar(titulo: 'Garantía #3508 – MARÍA DE LA HOZ')
      radicar(titulo: 'Garantía #3509 – MARIO DE LA CRUZ')

      get_pqr(q: 'maria de la hoz')

      expect(ids).to eq([maria.id])
    end

    it 'q: por el nombre del cliente de la ficha aunque el titulo no lo diga (BAN-12)' do
      andres = ficha(radicar(titulo: 'Garantía #1159'), cliente_nombre: 'ANDRÉS BARELA')
      ficha(radicar(titulo: 'Garantía #1160'), cliente_nombre: 'Zoila Pérez')
      ajeno(cliente_nombre: 'Andres Barela')

      get_pqr(q: 'andres barela')

      expect(ids).to eq([andres.id])
    end

    it 'factura: contiene el texto, sin comodines del usuario' do
      con_factura = ficha(radicar, factura_numero: 'FV-1001')
      ficha(radicar, factura_numero: 'FV-2002')
      ajeno(factura_numero: 'FV-1001')

      get_pqr(factura: 'v-100')
      expect(ids).to eq([con_factura.id])

      get_pqr(factura: '%')
      expect(ids).to be_empty
    end

    it 'producto: en el producto suelto o en cualquiera de los productos de la factura' do
      suelto = ficha(radicar, producto_nombre: 'Puerta Milano')
      en_lista = ficha(radicar, productos: [{ 'nombre' => 'Cerradura' }, { 'nombre' => 'Puerta Milano Plus' }])
      ficha(radicar, producto_nombre: 'Lampara')
      ajeno(producto_nombre: 'Puerta Milano')

      get_pqr(producto: 'milano')

      expect(ids).to contain_exactly(suelto.id, en_lista.id)
    end

    it 'compra_desde y compra_hasta: rango sobre la fecha de la factura, ambos incluidos' do
      enero = ficha(radicar, factura_fecha: Date.new(2026, 1, 1))
      ficha(radicar, factura_fecha: Date.new(2025, 12, 31))
      febrero = ficha(radicar, factura_fecha: Date.new(2026, 2, 28))
      ajeno(factura_fecha: Date.new(2026, 1, 15))

      get_pqr(compra_desde: '2026-01-01', compra_hasta: '2026-02-28')

      expect(ids).to contain_exactly(enero.id, febrero.id)
    end

    it 'compra_desde posterior a compra_hasta se lee al derecho (BAN-12)' do
      enero = ficha(radicar, factura_fecha: Date.new(2026, 1, 15))
      ficha(radicar, factura_fecha: Date.new(2026, 3, 1))

      get_pqr(compra_desde: '2026-02-28', compra_hasta: '2026-01-01')

      expect(ids).to eq([enero.id])
    end
  end

  describe 'origen' do
    it 'canal: por el tipo del inbox de la conversacion; manual = sin conversacion' do
      whatsapp = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false)
      por_whatsapp = radicar(conversation_id: create(:conversation, account: account, inbox: whatsapp.inbox).id)
      radicar(conversation_id: create(:conversation, account: account).id) # widget web
      manual = radicar
      ajeno

      get_pqr(canal: 'whatsapp')
      expect(ids).to eq([por_whatsapp.id])

      get_pqr(canal: %w[whatsapp manual])
      expect(ids).to contain_exactly(por_whatsapp.id, manual.id)
    end

    it 'creado_por: agente, asesor o migrado; origen=agente sigue funcionando' do
      del_agente = radicar(origen: :agente)
      del_asesor = radicar
      migrado = radicar.tap { |t| t.update!(pqrs_metadata: { 'migrado' => true }) }
      ajeno({ pqrs_metadata: { 'origen' => 'agente' } })

      get_pqr(creado_por: 'agente')
      expect(ids).to eq([del_agente.id])

      get_pqr(creado_por: 'asesor')
      expect(ids).to eq([del_asesor.id])

      get_pqr(creado_por: %w[migrado agente])
      expect(ids).to contain_exactly(migrado.id, del_agente.id)

      get_pqr(origen: 'agente')
      expect(ids).to eq([del_agente.id])
    end
  end

  describe 'amparo' do
    it 'dentro, fuera y sin fecha de compra, solo en expedientes de garantia' do
      radicada = Time.zone.local(2026, 11, 25, 12)
      dentro = ficha(radicar.tap { |t| t.update!(radicada_at: radicada) }, factura_fecha: Date.new(2026, 2, 10))
      fuera = ficha(radicar.tap { |t| t.update!(radicada_at: radicada) }, factura_fecha: Date.new(2024, 9, 13))
      sin_fecha = radicar
      ficha(radicar(motivo_pqr: motivo_logistica), factura_fecha: Date.new(2026, 2, 10)) # no es de garantia
      Helic3::Catalogo::Parametro.create!(account: otra, clave: 'amparo_garantia', valor: '12', unidad: 'meses')
      categoria_ajena = Helic3::Catalogo::Categoria.create!(account: otra, nombre: 'Garantía', codigo: 'garantia')
      ajeno({ categoria: categoria_ajena, radicada_at: radicada }, factura_fecha: Date.new(2026, 2, 10))

      get_pqr(amparo: 'dentro')
      expect(ids).to eq([dentro.id])

      get_pqr(amparo: 'fuera')
      expect(ids).to eq([fuera.id])

      get_pqr(amparo: 'sin_fecha')
      expect(ids).to eq([sin_fecha.id])
    end
  end

  describe 'reglas comunes' do
    it 'varios parametros se combinan con Y' do
      ambos = ficha(radicar(origen: :agente), ciudad: 'Armenia')
      ficha(radicar, ciudad: 'Armenia')
      radicar(origen: :agente)

      get_pqr(ciudad: 'Armenia', creado_por: 'agente')

      expect(ids).to eq([ambos.id])
    end

    it 'valores fuera de la lista, ids y fechas invalidas se ignoran sin error' do
      todos = [radicar, radicar].map(&:id)

      get_pqr(plazo: 'quizas', canal: 'fax', creado_por: 'robot', amparo: 'x', garantia_estado: 'otro',
              motivo_pqr_id: 'abc', assignee_id: 'nadie', radicada_desde: '2026-02-30',
              compra_hasta: 'ayer', ciudad: { 'a' => 'b' })

      expect(response).to have_http_status(:success)
      expect(ids).to match_array(todos)
    end

    it 'las metricas y Exportar cuentan lo mismo que la tabla' do
      ficha(radicar, ciudad: 'Armenia')
      ficha(radicar, ciudad: 'Armenia')
      ficha(radicar, ciudad: 'Pereira')

      get_pqr(ciudad: 'Armenia')
      expect(response.parsed_body['meta']['count']).to eq(2)
      expect(response.parsed_body['meta']['metricas']['radicadas']).to eq(2)

      get "/api/v1/accounts/#{account.id}/helic3/pqr/exportar", params: { ciudad: 'Armenia' },
                                                                headers: agent.create_new_auth_token
      filas = CSV.parse(response.body.delete_prefix("\xEF\xBB\xBF"), col_sep: ';', headers: true)
      expect(filas.pluck('Radicado').uniq.size).to eq(2)
    end
  end
end
