# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Migracion::ImportarGarantias do
  let(:account) { create(:account) }
  let!(:responsable) { create(:user, name: 'Experiencia al cliente', account: account) }

  let(:categoria) { Helic3::Catalogo::Categoria.create!(account: account, nombre: 'Garantía', codigo: 'garantia') }
  let!(:tipo) { Helic3::Catalogo::Tipo.create!(account: account, nombre: 'Garantia', codigo: 'garantia') }
  let!(:etapa) do
    Helic3::Catalogo::EtapaPqr.create!(account: account, nombre: 'Solucionado', codigo: 'solucionado', detiene_reloj: true)
  end
  let!(:resultado) do
    Helic3::Catalogo::Resultado.create!(account: account, nombre: 'Procede garantía', codigo: 'procede_garantia',
                                        cierra_pqr: true, abre_garantia: true)
  end
  let!(:motivo_pqr) do
    Helic3::Catalogo::MotivoPqr.create!(account: account, nombre: 'Garantía de producto', codigo: 'garantia_producto',
                                        categoria: categoria, abre_garantia: :siempre)
  end
  let!(:p_finalizada) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Garantía Finalizada',
                                              codigo: 'garantia_finalizada', es_terminal: true)
  end
  let!(:p_cambio) do
    Helic3::Catalogo::ProcesoGarantia.create!(account: account, nombre: 'Cambio de producto',
                                              codigo: 'cambio_producto', plazo_dias_habiles: 20)
  end
  let!(:m_calidad) do
    Helic3::Catalogo::MotivoGarantia.create!(account: account, nombre: 'Calidad - producto comprado',
                                             codigo: 'calidad_producto_comprado')
  end
  let!(:detalle) do
    Helic3::Catalogo::DetalleTipificado.create!(account: account, nombre: 'Producto desajustado',
                                                codigo: 'producto_desajustado', motivo_garantia: m_calidad)
  end
  let!(:cob_cali) { Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Cali', codigo: 'cali') }
  let!(:cob_bog) { Helic3::Catalogo::CoberturaCiudad.create!(account: account, nombre: 'Bogotá', codigo: 'bogota') }
  let!(:parametro) do
    Helic3::Catalogo::Parametro.create!(account: account, clave: 'plazo_respuesta_pqr', valor: '15', unidad: 'dias_habiles')
  end

  let(:csv) do
    <<~CSV
      Consecutivo,Fecha de creación,Prioridad,Centros de operacion,Etapa del Caso,Proceso PQR,Motivo,Detalle Tipificado,Telefono de contacto,Fecha de Finalizacion,productos,Seguimiento u/o Observaciones,Identificación,Nombre del Cliente,Apellido del Cliente,Correo Electrónico,Direccion,Factura / Pedido / Orden de Compra,nro factura,Ciudad,Fecha Última Compra,Tipo Identificación
      100,"19/08/2026, 9:00",Alta,OH CALI,Solucionado,PQR FINALIZADA,Calidad - Producto Comprado,Producto desajustado,3001112233,19/08/2026,MESA,Caso cerrado,30280717 ,Ana,Perez,ana@mail.com,Calle 1,DEJAR,FVE-00000828,Cali,01/06/2026,Cedula de ciudadania
      200,"21/10/2026, 10:00",Media,OH BOGOTA,En gestión,CAMBIO PRODUCTO,Calidad - Producto Comprado,Producto desajustado,3136141853,,SILLA,Caso abierto,30324974,Juan,Lopez,juan@mail.com,Calle 2,,FVE-00001111,Bogotá,05/07/2026,Cedula de ciudadania
    CSV
  end

  let(:corrida) { Helic3::Migracion::Corrida.create!(account: account, tipo: 'migracion', estado: 'simulando') }

  describe 'completar huecos desde el ERP' do
    # caso con teléfono, correo, dirección, ciudad y fecha de compra VACÍOS (con cédula)
    let(:csv) do
      <<~CSV
        Consecutivo,Fecha de creación,Prioridad,Centros de operacion,Etapa del Caso,Proceso PQR,Motivo,Detalle Tipificado,Telefono de contacto,Fecha de Finalizacion,productos,Seguimiento u/o Observaciones,Identificación,Nombre del Cliente,Apellido del Cliente,Correo Electrónico,Direccion,Factura / Pedido / Orden de Compra,nro factura,Ciudad,Fecha Última Compra,Tipo Identificación
        300,"19/08/2026, 9:00",Alta,OH CALI,Solucionado,PQR FINALIZADA,Calidad - Producto Comprado,Producto desajustado,,19/08/2026,MESA,Caso,30280717,Pedro,Gomez,,,,FVE-00000828,,,Cedula de ciudadania
      CSV
    end
    let(:cliente_erp) do
      Helic3::Erp::Customer.new(cedula: '30280717', nombre: 'IGNORAR', telefono: '3009998877',
                                email: 'erp@mail.com', ciudad: 'Cali', direccion: 'Cra 1 ERP')
    end

    before do
      allow(Helic3::Erp::Cache).to receive(:consultar)
        .and_return(Helic3::Erp::Cache::Resultado.new(cliente: cliente_erp, compras: []))
    end

    context 'en la migración real (simulacion: false)' do
      before { described_class.new(corrida: corrida, csv: csv, simulacion: false).call }

      let(:datos) { Helic3::Ticket.find_by(account: account, display_id: 300).datos }

      it 'rellena los campos vacíos del cliente con los del ERP, marcados como fuente erp' do
        expect(datos.ciudad).to eq('Cali')
        expect(datos.cliente_telefono).to eq('3009998877')
        expect(datos.cliente_email).to eq('erp@mail.com')
        expect(datos.direccion).to eq('Cra 1 ERP')
        expect(datos.fuentes['ciudad']).to eq('erp')
        expect(datos.fuentes['cliente_telefono']).to eq('erp')
      end

      it 'NO pisa lo que el DataGrid sí trae (el nombre queda con fuente migracion)' do
        expect(datos.cliente_nombre).to eq('Pedro Gomez')
        expect(datos.fuentes['cliente_nombre']).to eq('migracion')
      end

      it 'NO completa la fecha de compra desde el ERP (se queda como en el DataGrid)' do
        expect(datos.factura_fecha).to be_nil
      end

      it 'usa la ciudad que trajo el ERP para la cobertura de la garantía' do
        gar = Helic3::Ticket.find_by(account: account, display_id: 300).garantia
        expect(gar.cobertura_ciudad).to eq(cob_cali)
      end
    end

    it 'no consulta el ERP en la simulación (Siesa cobra y el rollback borraría el caché)' do
      described_class.new(corrida: corrida, csv: csv, simulacion: true).call
      expect(Helic3::Erp::Cache).not_to have_received(:consultar)
    end

    it 'consulta el ERP una sola vez por cédula, aunque se repita en varios casos' do
      otra = '301,"19/08/2026, 9:00",Alta,OH CALI,Solucionado,PQR FINALIZADA,Calidad - Producto Comprado,' \
             'Producto desajustado,,19/08/2026,SILLA,Caso,30280717,Pedro,Gomez,,,,FVE-00000900,,,Cedula de ciudadania'
      described_class.new(corrida: corrida, csv: "#{csv.chomp}\n#{otra}\n", simulacion: false).call
      expect(Helic3::Erp::Cache).to have_received(:consultar).once
    end

    it 'usa el nombre del ERP en el título cuando el DataGrid no trae nombre' do
      sin_nombre = csv.sub(',Pedro,Gomez,', ',,,')
      described_class.new(corrida: corrida, csv: sin_nombre, simulacion: false).call
      expect(Helic3::Ticket.find_by(account: account, display_id: 300).title).to include('IGNORAR')
    end

    it 'si el ERP falla, la migración sigue con lo del DataGrid (no bloquea)' do
      allow(Helic3::Erp::Cache).to receive(:consultar).and_raise(StandardError, 'Siesa caído')
      described_class.new(corrida: corrida, csv: csv, simulacion: false).call

      datos = Helic3::Ticket.find_by(account: account, display_id: 300).datos
      expect(datos.cliente_nombre).to eq('Pedro Gomez') # lo del DataGrid
      expect(datos.ciudad).to be_blank                  # el ERP no completó (falló)
    end

    it 'no consulta el ERP si al caso no le falta ningún dato del cliente' do
      completo = <<~CSV
        Consecutivo,Fecha de creación,Prioridad,Centros de operacion,Etapa del Caso,Proceso PQR,Motivo,Detalle Tipificado,Telefono de contacto,Fecha de Finalizacion,productos,Seguimiento u/o Observaciones,Identificación,Nombre del Cliente,Apellido del Cliente,Correo Electrónico,Direccion,Factura / Pedido / Orden de Compra,nro factura,Ciudad,Fecha Última Compra,Tipo Identificación
        300,"19/08/2026, 9:00",Alta,OH CALI,Solucionado,PQR FINALIZADA,Calidad - Producto Comprado,Producto desajustado,3001112233,19/08/2026,MESA,Caso,30280717,Pedro,Gomez,p@mail.com,Calle 1,,FVE-00000828,Cali,,Cedula de ciudadania
      CSV
      described_class.new(corrida: corrida, csv: completo, simulacion: false).call
      expect(Helic3::Erp::Cache).not_to have_received(:consultar)
    end

    it 'no vuelve a consultar el ERP para un caso ya migrado (se omite)' do
      described_class.new(corrida: corrida, csv: csv, simulacion: false).call
      otra = Helic3::Migracion::Corrida.create!(account: account, tipo: 'migracion', estado: 'confirmando')
      described_class.new(corrida: otra, csv: csv, simulacion: false).call

      # solo la primera corrida consultó; la segunda omitió el 300 sin pagar Siesa
      expect(Helic3::Erp::Cache).to have_received(:consultar).once
    end
  end

  describe 'migración real (simulacion: false)' do
    let!(:resultado_corrida) { described_class.new(corrida: corrida, csv: csv, simulacion: false).call }

    it 'crea las PQR con el consecutivo como número y el reloj detenido' do
      pqr = Helic3::Ticket.find_by(account: account, display_id: 100)
      expect(pqr.motivo_pqr).to eq(motivo_pqr)
      expect(pqr.etapa).to eq(etapa)
      expect(pqr.respondida_at).to eq(pqr.radicada_at)
      expect(pqr.datos.cedula).to eq('30280717')
      expect(pqr.datos.fuentes['cedula']).to eq('migracion')
    end

    it 'cierra la garantía del caso Solucionado con la fecha original a las 23:59' do
      gar = Helic3::Ticket.find_by(account: account, display_id: 100).garantia
      expect(gar.display_id).to eq(100)
      expect(gar.cerrada?).to be(true)
      expect(gar.cerrada_at.in_time_zone('America/Bogota').strftime('%Y-%m-%d %H:%M')).to eq('2026-08-19 23:59')
      expect(gar.observacion_cierre).to eq('Garantía migrada del CRM anterior')
      expect(gar.items.first.proceso).to eq(p_finalizada)
      expect(gar.items.first.resuelto?).to be(true)
    end

    it 'deja abierta la garantía del caso En gestión con el proceso de la columna' do
      gar = Helic3::Ticket.find_by(account: account, display_id: 200).garantia
      expect(gar.cerrada?).to be(false)
      expect(gar.items.first.proceso).to eq(p_cambio)
    end

    it 'escribe el último proceso del CRM anterior en la actividad de las cerradas que no venían finalizadas' do
      cambio = csv.sub('Solucionado,PQR FINALIZADA', 'Solucionado,CAMBIO PRODUCTO').sub(/^100,/, '300,')
      described_class.new(corrida: Helic3::Migracion::Corrida.create!(account: account, tipo: 'migracion', estado: 'confirmando'),
                          csv: cambio, simulacion: false).call

      expect(Helic3::Ticket.find_by(account: account, display_id: 300).actividades.first.detalle)
        .to include('Último proceso en el CRM anterior: CAMBIO PRODUCTO')
      expect(Helic3::Ticket.find_by(account: account, display_id: 100).actividades.first.detalle)
        .not_to include('Último proceso')
    end

    it 'deja el siguiente PQR en el consecutivo más alto + 1' do
      expect(Helic3::Ticket.create!(account: account, title: 'Nuevo', etapa: etapa).display_id).to eq(201)
    end

    it 'registra un Caso por consecutivo y cierra la corrida como completada' do
      corrida = resultado_corrida
      expect(corrida.estado).to eq('completada')
      expect(corrida.total_ok).to eq(2)
      expect(corrida.casos.creados.pluck(:consecutivo)).to contain_exactly(100, 200)
      expect(corrida.casos.find_by(consecutivo: 100).ticket_id).to be_present
    end
  end

  describe 'estados por etapa (revisión de Jhan)' do
    let(:header) do
      'Consecutivo,Fecha de creación,Prioridad,Centros de operacion,Etapa del Caso,Proceso PQR,Motivo,' \
        'Detalle Tipificado,Telefono de contacto,Fecha de Finalizacion,productos,Seguimiento u/o Observaciones,' \
        'Identificación,Nombre del Cliente,Apellido del Cliente,Correo Electrónico,Direccion,' \
        'Factura / Pedido / Orden de Compra,nro factura,Ciudad,Fecha Última Compra,Tipo Identificación'
    end

    it 'acepta un Nuevo sin proceso como garantía abierta sin proceso' do
      fila = '600,"10/09/2026, 11:00",Media,OH CALI,Nuevo,,Calidad - Producto Comprado,Producto desajustado,' \
             '3001112233,,MESA,Caso,30280717,Ana,Perez,a@mail.com,Calle,,,Cali,,Cedula de ciudadania'
      described_class.new(corrida: corrida, csv: "#{header}\n#{fila}\n", simulacion: false).call

      gar = Helic3::Ticket.find_by(account: account, display_id: 600).garantia
      expect(gar.cerrada?).to be(false)
      expect(gar.items.first.proceso).to be_nil
    end

    it 'cierra una Solucionado sin fecha con la fecha calculada (creación + plazo de garantía)' do
      Helic3::Catalogo::Parametro.create!(account: account, clave: 'plazo_total_garantia', valor: '30', unidad: 'dias_habiles')
      fila = '601,"01/06/2026, 9:00",Media,OH CALI,Solucionado,PQR FINALIZADA,Calidad - Producto Comprado,' \
             'Producto desajustado,3001112233,,MESA,Caso,30280717,Ana,Perez,a@mail.com,Calle,,,Cali,,Cedula de ciudadania'
      described_class.new(corrida: corrida, csv: "#{header}\n#{fila}\n", simulacion: false).call

      gar = Helic3::Ticket.find_by(account: account, display_id: 601).garantia
      esperado = Helic3::CalendarioHabil.new.sumar_dias_habiles(Date.new(2026, 6, 1), 30)
      expect(gar.cerrada?).to be(true)
      expect(gar.cerrada_at.in_time_zone('America/Bogota').to_date).to eq(esperado)
    end
  end

  describe 'simulación (simulacion: true)' do
    let!(:resultado_corrida) { described_class.new(corrida: corrida, csv: csv, simulacion: true).call }

    it 'no deja ninguna PQR ni garantía en la base' do
      expect(Helic3::Ticket.where(account: account).count).to eq(0)
      expect(Helic3::Garantia.where(account: account).count).to eq(0)
    end

    it 'sí deja el reporte, con los casos en ok y sin ticket_id' do
      corrida = resultado_corrida
      expect(corrida.estado).to eq('simulado')
      expect(corrida.total_ok).to eq(2)
      expect(corrida.casos.creados.count).to eq(2)
      expect(corrida.casos.find_by(consecutivo: 100).ticket_id).to be_nil
    end
  end

  describe 'simular y confirmar sobre la misma corrida (como la pantalla)' do
    it 'crea todos los casos y deja una fila real en ok por cada uno' do
      described_class.new(corrida: corrida, csv: csv, simulacion: true).call
      described_class.new(corrida: corrida, csv: csv, simulacion: false).call

      expect(corrida.reload.estado).to eq('completada')
      expect(Helic3::Ticket.where(account: account).count).to eq(2)
      expect(corrida.casos.count).to eq(2)
      expect(corrida.casos.creados.where(simulacion: false).where.not(ticket_id: nil).count).to eq(2)
    end

    it 'purga el CSV al terminar' do
      corrida.archivo.attach(io: StringIO.new(csv), filename: 'datagrid.csv', content_type: 'text/csv')
      described_class.new(corrida: corrida, csv: csv, simulacion: true).call
      expect(corrida.reload.archivo.attached?).to be(true)

      described_class.new(corrida: corrida, csv: csv, simulacion: false).call
      expect(corrida.reload.archivo.attached?).to be(false)
    end
  end

  describe 'secuencias tras simular con la base vacía' do
    it 'deja el siguiente PQR en 1 y la siguiente garantía en radicado_garantia_inicio' do
      Helic3::Catalogo::Parametro.create!(account: account, clave: 'radicado_garantia_inicio', valor: '500', unidad: 'cantidad')
      described_class.new(corrida: corrida, csv: csv, simulacion: true).call

      ticket = Helic3::Ticket.create!(account: account, title: 'Nuevo', etapa: etapa)
      expect(ticket.display_id).to eq(1)
      expect(Helic3::Garantia.create!(account: account, ticket: ticket).display_id).to eq(500)
    end
  end

  describe 'validación previa de catálogos' do
    it 'deja la corrida fallida con el detalle que falta y no crea casos' do
      described_class.new(corrida: corrida, csv: csv.sub(',Producto desajustado,3001112233', ',Detalle inventado,3001112233'),
                          simulacion: false).call

      expect(corrida.reload.estado).to eq('fallida')
      expect(corrida.mensaje_error).to include("detalle tipificado 'Detalle inventado'")
      expect(corrida.casos).to be_empty
      expect(Helic3::Ticket.where(account: account)).to be_empty
    end
  end

  describe 'garantía abierta con un proceso fuera de la Tabla 4' do
    it 'sale fallida con su mensaje, nunca ok sin proceso' do
      described_class.new(corrida: corrida, csv: csv.sub('CAMBIO PRODUCTO', 'PROCESO RARO'), simulacion: false).call

      caso = corrida.casos.find_by(consecutivo: 200)
      expect(caso.resultado).to eq('fallido')
      expect(caso.mensaje).to include("proceso 'PROCESO RARO'")
      expect(Helic3::Ticket.find_by(account: account, display_id: 200)).to be_nil
    end
  end

  describe 'idempotencia y colisión' do
    it 'omite los casos ya migrados al correr el mismo archivo en una corrida nueva' do
      described_class.new(corrida: corrida, csv: csv, simulacion: false).call
      otra = Helic3::Migracion::Corrida.create!(account: account, tipo: 'migracion', estado: 'confirmando')
      segunda = described_class.new(corrida: otra, csv: csv, simulacion: false).call

      expect(Helic3::Ticket.where(account: account).count).to eq(2)
      expect(segunda.total_omitidos).to eq(2)
    end

    it 'marca número ocupado si un consecutivo ya lo tiene un caso no migrado' do
      Helic3::Ticket.create!(account: account, title: 'Caso real', motivo_pqr: motivo_pqr,
                             categoria: categoria, etapa: etapa).update_columns(display_id: 100)
      resultado = described_class.new(corrida: corrida, csv: csv, simulacion: false).call

      caso = resultado.casos.find_by(consecutivo: 100)
      expect(caso.resultado).to eq('fallido')
      expect(caso.mensaje).to match(/número ocupado/)
    end
  end
end
