# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Cargas::ImportarDevoluciones do
  let(:account) { create(:account) }
  let(:archivo) do
    <<~CSV
      DEVOLUCIONES DE DINERO;;;;;
      Reporte de servicio al cliente;;;;;
      NOMBRE;VALOR DE DEVOLUCIÓN;Mes de devolución;MES DE FACTURACION;TIENDA;MOTIVO
      Ana;$ 120.000;Enero;Diciembre;CALI SUR;Producto defectuoso
      Luis;80000,50;2026-02-01;;OM ARMENIA AXM;Garantia
      Eva;;Marzo;;CALI SUR;Sin valor
    CSV
  end
  let(:usuario) { create(:user, account: account) }

  def importar(contenido, modo: 'sobrescribir', anio: 2026)
    carga = Helic3::Carga.create!(account: account, tipo: 'devoluciones', modo: modo, usuario: usuario, anio: anio,
                                  nombre_archivo: 'devoluciones.csv', estado: 'procesando')
    carga.archivo.attach(io: StringIO.new(contenido), filename: 'devoluciones.csv', content_type: 'text/csv')
    described_class.call(carga: carga)
    carga.reload
  end

  it 'salta las filas de titulo, lee el encabezado y guarda las devoluciones del año de la carga' do
    carga = importar(archivo)

    expect(carga).to have_attributes(estado: 'completado', filas_leidas: 3, filas_insertadas: 2, filas_omitidas: 1)
    expect(carga.errores).to eq([{ 'fila' => 6, 'error' => 'valor o mes de devolucion ilegible' }])
    expect(Helic3::DevolucionDinero.order(:mes_devolucion).map { |d| d.slice(:anio, :mes_devolucion, :mes_facturacion, :valor) })
      .to eq([{ 'anio' => 2026, 'mes_devolucion' => 1, 'mes_facturacion' => 12, 'valor' => 120_000 },
              { 'anio' => 2026, 'mes_devolucion' => 2, 'mes_facturacion' => nil, 'valor' => 80_000.5 }])
  end

  it 'pasa la tienda por su alias y lista las que no casan con ninguna factura' do
    Helic3::CentroOperacionAlias.create!(account: account, nombre_alterno: 'CALI SUR', nombre: 'OM CALI SUR')
    carga_facturas = Helic3::Carga.create!(account: account, tipo: 'facturas', modo: 'anexar', usuario: usuario,
                                           nombre_archivo: 'facturas.csv', estado: 'completado')
    Helic3::FacturaVenta.create!(account: account, carga: carga_facturas, numero_documento: 'FV-1', centro_operacion: 'OM CALI SUR',
                                 fecha: Date.new(2026, 1, 5), valor_subtotal: 1000)

    carga = importar(archivo)

    expect(Helic3::DevolucionDinero.where(nombre: 'Ana').sole.tienda).to eq('OM CALI SUR')
    expect(carga.tiendas_sin_casar).to eq(['OM ARMENIA AXM'])
  end

  it 'sobrescribir reemplaza los meses del archivo en ese año, sin duplicar ni tocar otros meses o años' do
    importar(archivo)
    Helic3::DevolucionDinero.create!(account: account, carga: Helic3::Carga.last, anio: 2026, mes_devolucion: 7, valor: 5)
    Helic3::DevolucionDinero.create!(account: account, carga: Helic3::Carga.last, anio: 2025, mes_devolucion: 1, valor: 9)

    importar(archivo)

    expect(Helic3::DevolucionDinero.where(anio: 2026).pluck(:mes_devolucion)).to contain_exactly(1, 2, 7)
    expect(Helic3::DevolucionDinero.where(anio: 2025).count).to eq(1)
  end

  it 'anexar omite las filas identicas a una ya cargada y agrega las nuevas' do
    importar(archivo)

    carga = importar("#{archivo}Sol;5000;Abril;;AXM;Otro\n", modo: 'anexar')

    expect(carga).to have_attributes(filas_leidas: 4, filas_insertadas: 1, filas_omitidas: 3)
    expect(Helic3::DevolucionDinero.count).to eq(3)
  end

  it 'si faltan columnas la carga queda fallida, nombrandolas' do
    expect { importar("NOMBRE;TIENDA\nAna;CALI SUR\n") }.to raise_error(Helic3::Cargas::ImportarFacturas::ColumnasFaltantes)

    expect(Helic3::Carga.last.estado).to eq('fallido')
    expect(Helic3::Carga.last.errores.last['error']).to include('VALOR DE DEVOLUCION', 'MOTIVO')
  end

  describe '.parsear_mes' do
    it 'entiende nombres, abreviaturas, numeros y fechas' do
      { 'Enero' => 1, 'SEPTIEMBRE' => 9, 'Setiembre' => 9, 'sept.' => 9, 'febr' => 2, 'Marzo 2026' => 3, '12' => 12,
        '2026-11-01' => 11, '13' => nil, 'xx' => nil, nil => nil }.each do |texto, mes|
        expect(described_class.parsear_mes(texto)).to eq(mes), "#{texto.inspect} -> #{mes.inspect}"
      end
    end
  end
end
