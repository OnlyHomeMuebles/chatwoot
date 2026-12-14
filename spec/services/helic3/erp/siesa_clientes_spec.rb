# frozen_string_literal: true

require 'rails_helper'

# ERP-05 / CIU-02: parser de la consulta de clientes de Siesa HUB. Arma el Customer con
# identificacion, nombre, contacto y la ciudad traducida del codigo DANE (idDepto + idCiudad)
# contra el catalogo helic3_municipios.
RSpec.describe Helic3::Erp::SiesaClientes do
  # Fila como la devuelve la consulta real (campos camelCase, sin prefijo f200_).
  def fila(overrides = {})
    { 'id' => '26478046', 'razonSocial' => 'LLANOS HERRERA MAGDA JOHANA',
      'apellido1' => 'LLANOS', 'apellido2' => 'HERRERA', 'nombres' => 'MAGDA JOHANA',
      'direccion1' => 'CR 1 A 1 62 115', 'idPais' => '169', 'idDepto' => '63', 'idCiudad' => '001',
      'telefono' => '3219222701', 'email' => 'JOHNALLANOS@HOTMAIL.COM' }.merge(overrides)
  end

  def respuesta(*filas)
    { 'codigo' => 0, 'detalle' => { 'Table' => filas } }
  end

  # Catalogo minimo para los casos de ciudad: Armenia (63001). Se aisla del sembrado completo.
  before do
    Helic3::MunicipioAlias.delete_all
    Helic3::Municipio.delete_all
    Helic3::Departamento.delete_all
  end

  let!(:armenia) do
    quindio = Helic3::Departamento.create!(codigo_dane: '63', nombre: 'Quindío')
    Helic3::Municipio.create!(codigo_dane: '63001', nombre: 'Armenia', departamento: quindio)
  end

  it 'arma el nombre en orden natural y trae telefono, correo y direccion' do
    cli = described_class.parsear(respuesta(fila), cedula: '26478046')

    expect(cli.nombre).to eq('MAGDA JOHANA LLANOS HERRERA')
    expect(cli.cedula).to eq('26478046')
    expect(cli.telefono).to eq('3219222701')
    expect(cli.email).to eq('JOHNALLANOS@HOTMAIL.COM')
    expect(cli.direccion).to eq('CR 1 A 1 62 115')
  end

  # CIU-02 · CA#1: resolucion del codigo DANE contra el catalogo.
  it 'codigo separado (idDepto + idCiudad): resuelve nombre y municipio_id' do
    cli = described_class.parsear(respuesta(fila), cedula: '26478046')

    expect(cli.ciudad).to eq('Armenia')
    expect(cli.municipio_id).to eq(armenia.id)
  end

  it 'codigo completo (5 digitos en idCiudad): cruza directo' do
    cli = described_class.parsear(respuesta(fila('idDepto' => '', 'idCiudad' => '63001')), cedula: '26478046')

    expect(cli.ciudad).to eq('Armenia')
    expect(cli.municipio_id).to eq(armenia.id)
  end

  it 'codigo inexistente en el catalogo: ciudad vacia, warning, nunca inventa' do
    expect(Rails.logger).to receive(:warn).with(/99999/)
    cli = described_class.parsear(respuesta(fila('idDepto' => '99', 'idCiudad' => '999')), cedula: '26478046')

    expect(cli.ciudad).to be_nil
    expect(cli.municipio_id).to be_nil
  end

  it 'pais distinto de Colombia (idPais != 169): ciudad vacia aunque el codigo exista' do
    cli = described_class.parsear(respuesta(fila('idPais' => '170')), cedula: '26478046')

    expect(cli.ciudad).to be_nil
    expect(cli.municipio_id).to be_nil
  end

  it 'no resuelve un municipio desactivado (coherente con el selector de captura)' do
    armenia.update!(activo: false)
    cli = described_class.parsear(respuesta(fila), cedula: '26478046')

    expect(cli.ciudad).to be_nil
    expect(cli.municipio_id).to be_nil
  end

  it 'para una empresa (sin nombres) usa la razon social' do
    empresa = fila('nombres' => '', 'razonSocial' => 'MUEBLES ONLY HOME SAS')
    expect(described_class.parsear(respuesta(empresa), cedula: '900123456').nombre).to eq('MUEBLES ONLY HOME SAS')
  end

  it 'con filas duplicadas (una por empresa idCia) arma un solo cliente con la primera' do
    cli = described_class.parsear(respuesta(fila('idCia' => 1), fila('idCia' => 2)), cedula: '26478046')
    expect(cli).to be_a(Helic3::Erp::Customer)
    expect(cli.nombre).to eq('MAGDA JOHANA LLANOS HERRERA')
  end

  it 'campos de contacto vacios quedan en nil, no en cadena vacia' do
    cli = described_class.parsear(respuesta(fila('telefono' => '', 'email' => '', 'direccion1' => '')),
                                  cedula: '26478046')
    expect(cli.telefono).to be_nil
    expect(cli.email).to be_nil
    expect(cli.direccion).to be_nil
  end

  it 'devuelve nil si la cedula no esta en el maestro (sin registros)' do
    sin_registros = { 'codigo' => 1, 'detalle' => 'No se encontraron registros' }
    expect(described_class.parsear(sin_registros, cedula: '999')).to be_nil
  end
end
