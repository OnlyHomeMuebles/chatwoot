# frozen_string_literal: true

require 'rails_helper'

# CIU-03 / Jhan (rendimiento): la pantalla debe pintar el catalogo de municipios UNA sola vez
# (en un <template> que el JS clona), no un <select> con los ~1.122 municipios por cada fila.
# Es un view spec para no depender del build de Vite del layout de Super Admin, igual que el
# request spec de index (que no corre en local por ViteRuby::MissingEntrypointError).
RSpec.describe 'helic3/super_admin/normalizaciones/index', type: :view do
  let(:account) { create(:account) }
  let(:cali) { Helic3::Municipio.find_by!(codigo_dane: '76001') }
  let(:buga) { Helic3::Municipio.find_by!(codigo_dane: '76111') }
  let(:palmira) { Helic3::Municipio.find_by!(codigo_dane: '76520') }

  before do
    allow(view).to receive(:protect_against_forgery?).and_return(false)
    Helic3::Municipio.delete_all
    Helic3::Departamento.delete_all
    valle = Helic3::Departamento.create!(codigo_dane: '76', nombre: 'Valle del Cauca')
    Helic3::Municipio.create!(codigo_dane: '76001', nombre: 'Cali', departamento: valle)
    Helic3::Municipio.create!(codigo_dane: '76111', nombre: 'Buga', departamento: valle)
    Helic3::Municipio.create!(codigo_dane: '76520', nombre: 'Palmira', departamento: valle)

    municipios = Helic3::Municipio.activos.includes(:departamento).order(:nombre)
    assign(:municipios, municipios)
    assign(:etiqueta_municipio, municipios.to_h { |m| [m.id, "#{m.nombre} (#{m.departamento.nombre})"] })

    fila = Helic3::Normalizacion::Analizador::Fila
    # 5 filas con ciudades distintas: una automatica (propone Cali) y cuatro a elegir.
    assign(:filas, [
             fila.new('Cali', 3, cali, :automatico),
             fila.new('Buba', 1, nil, :sin_coincidencia),
             fila.new('La Union', 2, nil, :ambiguo),
             fila.new('Xyz', 1, nil, :sin_coincidencia),
             fila.new('Abc', 1, nil, :sin_coincidencia)
           ])
    assign(:corridas, Helic3::Normalizacion::Corrida.none)
    assign(:en_curso, false)
    assign(:cuenta, account)
    assign(:cuentas, [account])
  end

  it 'pinta cada municipio una sola vez como <option> (un solo catalogo, no uno por fila)' do
    render

    [cali, buga, palmira].each do |m|
      ocurrencias = rendered.scan(/<option value="#{m.id}"/).size
      expect(ocurrencias).to eq(1), "#{m.nombre} aparece #{ocurrencias} veces como <option>, esperaba 1"
    end
  end

  it 'incluye un unico <template> con el catalogo de municipios' do
    render

    expect(rendered.scan('<template').size).to eq(1)
  end

  # El contrato del form no cambia: cada fila manda decisiones[i][valor]; la fila automatica
  # ademas trae su municipio_id ya lleno (hidden), para que aplicar sin tocar mande lo propuesto.
  it 'conserva el contrato del form: valor por fila y municipio_id en la fila automatica' do
    render

    expect(rendered).to include('decisiones[0][valor]')
    expect(rendered).to match(/name="decisiones\[0\]\[municipio_id\]"[^>]*value="#{cali.id}"/)
  end

  # Edge: un alias puede proponer un municipio inactivo (no esta en el catalogo activo ni en el
  # hash de etiquetas). La fila automatica debe mostrar su nombre, no una etiqueta vacia.
  it 'muestra el nombre de un municipio inactivo propuesto, sin dejar la etiqueta vacia' do
    valle = Helic3::Departamento.find_by!(codigo_dane: '76')
    inactivo = Helic3::Municipio.create!(codigo_dane: '05001', nombre: 'Medellín', departamento: valle, activo: false)
    assign(:filas, [Helic3::Normalizacion::Analizador::Fila.new('mede', 1, inactivo, :automatico)])

    render

    expect(rendered).to include('Medellín')
  end
end
