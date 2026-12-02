require 'rails_helper'

RSpec.describe Helic3::Exportaciones::BandejaPqr do
  let(:account) { create(:account) }
  let(:motivo_pqr) { Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto') }
  let(:motivos_garantia) { Helic3::Catalogo::MotivoGarantia.where(account: account).order(:id).first(2) }
  let(:recoleccion) { Helic3::Catalogo::ProcesoGarantia.find_by!(account: account, codigo: 'recoleccion') }
  let(:ticket) { Helic3::Casos::Radicar.new(account: account, titulo: 'Caso', motivo_pqr: motivo_pqr).call }

  before { Helic3::Catalogo::SeederService.new(account).sembrar! }

  def exportar
    csv = described_class.new(account.tickets).csv
    expect(csv).to start_with("\xEF\xBB\xBF")
    CSV.parse(csv.delete_prefix("\xEF\xBB\xBF"), col_sep: ';', headers: true)
  end

  it 'trae las 47 columnas con los encabezados en español' do
    ticket

    encabezados = exportar.headers

    expect(encabezados.size).to eq(47)
    expect(encabezados.first(3)).to eq(['Radicado', 'Fecha de radicación', 'Origen'])
    expect(encabezados.last).to eq('Registrado en Helic3')
  end

  it 'una garantia con dos productos sale en dos filas, cada una con su motivo y proceso' do
    garantia = Helic3::Garantia.create!(account: account, ticket: ticket)
    garantia.items.create!(account: account, producto_nombre: 'Cama King', motivo_garantia: motivos_garantia.first)
            .avanzar_a!(recoleccion, decision: 'reparacion')
    garantia.items.create!(account: account, producto_nombre: 'Nochero Sion', motivo_garantia: motivos_garantia.last)

    filas = exportar

    expect(filas.size).to eq(2)
    expect(filas.pluck('Radicado').uniq).to eq([ticket.numero_radicado])
    expect(filas.pluck('Producto')).to eq(['Cama King', 'Nochero Sion'])
    expect(filas.pluck('Motivo de garantía')).to eq(motivos_garantia.map(&:nombre))
    expect(filas.pluck('Proceso de garantía')).to eq([recoleccion.nombre, nil])
    expect(filas.pluck('Decisión')).to eq(['reparacion', nil])
    expect(filas.map { |fila| fila.fields('Garantía', 'Estado garantía') }.uniq)
      .to eq([[garantia.reload.numero_radicado, 'En proceso']])
  end

  it 'sin garantia, sale una fila por producto de la devolucion' do
    motivo = Helic3::Catalogo::MotivoDevolucion.create!(account: account, nombre: 'Cambio de talla', codigo: 'cambio_talla')
    devolucion = Helic3::Devolucion.create!(account: account, ticket: ticket, abierta_at: Time.current)
    devolucion.items.create!(account: account, producto_nombre: 'Silla Nogal', motivo_devolucion: motivo)

    fila = exportar.first

    expect(fila['Producto']).to eq('Silla Nogal')
    expect(fila['Motivo de devolución']).to eq('Cambio de talla')
    expect(fila['Devolución']).to eq(devolucion.reload.numero_radicado)
    expect(fila['Estado devolución']).to eq('En proceso')
    expect(fila['Garantía']).to be_nil
  end

  it 'sin garantia ni devolucion, sale una fila por producto de la ficha, o una sola si no hay' do
    Helic3::TicketDato.find_or_initialize_by(ticket: ticket)
                      .update!(account: account, productos: [{ 'nombre' => 'Sofá', 'referencia' => 'SF-1' },
                                                             { 'nombre' => 'Mesa', 'referencia' => 'MS-2' }])
    Helic3::Casos::Radicar.new(account: account, titulo: 'Sin productos', motivo_pqr: motivo_pqr).call

    filas = exportar

    expect(filas.size).to eq(3)
    expect(filas.map { |fila| [fila['Producto'], fila['Referencia']] }).to contain_exactly(
      %w[Sofá SF-1], %w[Mesa MS-2], [nil, nil]
    )
  end

  it 'un caso migrado lleva su origen, su consecutivo anterior y la fecha real de radicacion' do
    ticket.update!(radicada_at: Time.zone.parse('2024-03-05 15:30 UTC'),
                   pqrs_metadata: { 'migrado' => true, 'consecutivo_anterior' => '3457' })

    fila = exportar.first

    expect(fila['Origen']).to eq('Migración')
    expect(fila['Fecha de radicación']).to eq('05/03/2024 10:30')
    expect(fila['Consecutivo CRM anterior']).to eq('3457')
    expect(fila['Registrado en Helic3']).not_to eq(fila['Fecha de radicación'])
  end

  it 'deja como texto la identificacion y neutraliza las formulas en el resto' do
    ticket.update!(description: '=HYPERLINK("http://x")')
    Helic3::TicketDato.find_or_initialize_by(ticket: ticket)
                      .update!(account: account, cedula: '0012345678', cliente_telefono: '+57 300 123 4567')

    csv = described_class.new(account.tickets).csv
    fila = exportar.first

    expect(csv).to include('"=""0012345678"""')
    expect(fila['Identificación']).to eq('="0012345678"')
    expect(fila['Teléfono']).to eq('="+57 300 123 4567"')
    expect(fila['Observación de radicación']).to eq(%('=HYPERLINK("http://x")))
    expect(csv).not_to include('nil')
  end
end
