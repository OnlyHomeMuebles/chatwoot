# frozen_string_literal: true

require 'rails_helper'

# CIU-03: normaliza un texto de ciudad y lo empareja con un municipio del catalogo.
RSpec.describe Helic3::Municipios::Resolver do
  before do
    Helic3::MunicipioAlias.delete_all
    Helic3::Municipio.delete_all
    Helic3::Departamento.delete_all

    # "La Unión" existe en varios departamentos: emparejar debe marcarlo ambiguo.
    valle = Helic3::Departamento.create!(codigo_dane: '76', nombre: 'Valle del Cauca')
    narino = Helic3::Departamento.create!(codigo_dane: '52', nombre: 'Nariño')
    Helic3::Municipio.create!(codigo_dane: '76400', nombre: 'La Unión', departamento: valle)
    Helic3::Municipio.create!(codigo_dane: '52399', nombre: 'La Unión', departamento: narino)
  end

  let!(:bogota) do
    bogota_dc = Helic3::Departamento.create!(codigo_dane: '11', nombre: 'Bogotá, D.C.')
    Helic3::Municipio.create!(codigo_dane: '11001', nombre: 'Bogotá, D.C.', departamento: bogota_dc)
  end

  describe '.normalizar' do
    it 'baja a minusculas, quita tildes, puntuacion y espacios repetidos' do
      expect(described_class.normalizar('  Santiago  de  CALI ')).to eq('santiago de cali')
      expect(described_class.normalizar('Nariño')).to eq('narino')
    end

    it 'quita los adornos de capital (d.c., d.t., distrito capital)' do
      expect(described_class.normalizar('Bogotá, D.C.')).to eq('bogota')
      expect(described_class.normalizar('BOGOTA DC')).to eq('bogota')
      expect(described_class.normalizar('Bogotá Distrito Capital')).to eq('bogota')
      expect(described_class.normalizar('Santa Marta D.T.')).to eq('santa marta')
    end
  end

  describe '.emparejar' do
    # CA#1: las cuatro variantes de Bogota caen en el mismo municipio, automaticamente.
    it 'empareja variantes del mismo nombre con un unico municipio (automatico)' do
      ['BOGOTA', 'Bogota DC', 'bogotá d.c.', 'Bogotá, D.C.'].each do |texto|
        resultado = described_class.emparejar(texto)
        expect(resultado.municipio).to eq(bogota)
        expect(resultado.estado).to eq(:automatico)
      end
    end

    # CA#2: un nombre en dos departamentos nunca es automatico.
    it 'marca ambiguo un nombre que existe en varios departamentos' do
      resultado = described_class.emparejar('La Union')

      expect(resultado.municipio).to be_nil
      expect(resultado.estado).to eq(:ambiguo)
    end

    it 'marca sin_coincidencia un valor que no existe en el catalogo' do
      resultado = described_class.emparejar('Barrio El Poblado 123')

      expect(resultado.municipio).to be_nil
      expect(resultado.estado).to eq(:sin_coincidencia)
    end

    it 'un alias guardado gana y resuelve directo (automatico)' do
      Helic3::MunicipioAlias.create!(municipio: bogota, alias_normalizado: 'la capital')

      resultado = described_class.emparejar('LA CAPITAL')

      expect(resultado.municipio).to eq(bogota)
      expect(resultado.estado).to eq(:automatico)
    end

    it 'un municipio desactivado no se empareja por nombre (coherente con la captura)' do
      bogota.update!(activo: false)

      expect(described_class.emparejar('Bogotá, D.C.').estado).to eq(:sin_coincidencia)
    end

    # CIU-04: cuando el agente pregunta el departamento, lo usa para desambiguar (CA#2).
    context 'with departamento (desambiguación del agente)' do
      it 'el departamento resuelve un nombre que estaba en varios (automatico)' do
        resultado = described_class.emparejar('La Union', departamento: 'Valle del Cauca')

        expect(resultado.estado).to eq(:automatico)
        expect(resultado.municipio.codigo_dane).to eq('76400')
      end

      it 'ignora tildes y mayúsculas del departamento' do
        expect(described_class.emparejar('La Union', departamento: 'NARIÑO').municipio.codigo_dane).to eq('52399')
      end

      it 'si el departamento no coincide con ningún candidato, queda sin coincidencia' do
        expect(described_class.emparejar('La Union', departamento: 'Antioquia').estado).to eq(:sin_coincidencia)
      end
    end
  end

  # CIU-04: la ciudad oficial se deriva del municipio elegido en el catálogo (no se teclea).
  describe '.ciudad_de' do
    it 'devuelve el nombre oficial del municipio activo dado su id' do
      expect(described_class.ciudad_de(bogota.id)).to eq('Bogotá, D.C.')
    end

    it 'devuelve nil cuando no se dio municipio' do
      expect(described_class.ciudad_de(nil)).to be_nil
      expect(described_class.ciudad_de('')).to be_nil
    end

    it 'falla si el municipio no existe (no se inventa una ciudad)' do
      expect { described_class.ciudad_de(0) }.to raise_error(ActiveRecord::RecordNotFound)
    end

    it 'falla si el municipio está desactivado (coherente con emparejar)' do
      bogota.update!(activo: false)

      expect { described_class.ciudad_de(bogota.id) }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  # Jhan (rendimiento): emparejar con un indice precomputado debe dar exactamente el mismo
  # resultado que armandolo en cada llamada. Cubre las cinco variantes que pidio revisar.
  describe '.emparejar con indice precomputado' do
    it 'da el mismo estado y municipio que sin indice, en todas las variantes' do
      Helic3::MunicipioAlias.create!(municipio: bogota, alias_normalizado: 'la capital')
      antioquia = Helic3::Departamento.create!(codigo_dane: '05', nombre: 'Antioquia')
      Helic3::Municipio.create!(codigo_dane: '05001', nombre: 'Medellín', departamento: antioquia, activo: false)

      indice = described_class.construir_indice

      ['BOGOTA', 'Bogotá, D.C.', 'La Union', 'LA CAPITAL', 'Medellín', 'Barrio xyz 123', ''].each do |texto|
        con = described_class.emparejar(texto, indice)
        sin = described_class.emparejar(texto)
        expect(con.estado).to eq(sin.estado), "estado difiere para #{texto.inspect}"
        expect(con.municipio).to eq(sin.municipio), "municipio difiere para #{texto.inspect}"
      end
    end
  end
end
