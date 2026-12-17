# frozen_string_literal: true

require 'rails_helper'

# FMT-08: Productos normaliza la lista de elementos (de un set) que el operador arma
# en el modal. Solo valen para el documento; cada fila trae marcadores editables.
RSpec.describe Helic3::Formatos::Productos do
  describe 'normalización de las filas' do
    it 'descarta las claves que no son marcadores editables y deja solo texto' do
      productos = described_class.new(
        [{ 'PRODUCTO' => '  Sofá   Milano ', 'CLIENTE' => 'colado', 'TELEFONO' => '3001234567' }]
      )

      expect(productos.filas).to eq([{ 'PRODUCTO' => 'Sofá Milano' }])
    end

    it 'acepta claves símbolo y convierte el valor a texto' do
      productos = described_class.new([{ PRODUCTO: 123 }])

      expect(productos.filas).to eq([{ 'PRODUCTO' => '123' }])
    end
  end

  describe '#vacia? y #excede?' do
    it 'vacia? es true cuando no llegó ninguna fila' do
      expect(described_class.new([]).vacia?).to be(true)
    end

    it 'excede? es true con más de 20 filas' do
      filas = Array.new(21) { { 'PRODUCTO' => 'x' } }

      expect(described_class.new(filas).excede?).to be(true)
    end

    it 'excede? es false con exactamente 20 filas' do
      filas = Array.new(20) { { 'PRODUCTO' => 'x' } }

      expect(described_class.new(filas).excede?).to be(false)
    end
  end

  describe '#unidos' do
    it 'une los valores de cada marcador en el orden de las filas y salta los vacíos' do
      productos = described_class.new(
        [{ 'PRODUCTO' => 'Mesa', 'PRODUCTO_NUEVO' => 'Mesa Nogal' },
         { 'PRODUCTO' => 'Silla', 'PRODUCTO_NUEVO' => '' }]
      )

      expect(productos.unidos).to eq('PRODUCTO' => 'Mesa, Silla', 'PRODUCTO_NUEVO' => 'Mesa Nogal')
    end
  end

  describe '#vacios' do
    it 'nombra la casilla y el número de elemento de cada marcador usado que quedó vacío' do
      productos = described_class.new(
        [{ 'PRODUCTO' => 'Mesa', 'PRODUCTO_NUEVO' => 'Mesa Nogal' },
         { 'PRODUCTO' => 'Silla', 'PRODUCTO_NUEVO' => '' }]
      )

      expect(productos.vacios(%w[PRODUCTO PRODUCTO_NUEVO])).to eq(['Producto nuevo (elemento 2)'])
    end

    it 'solo reporta los marcadores que la plantilla usa' do
      productos = described_class.new([{ 'PRODUCTO' => '' }])

      # la plantilla usa PRODUCTO_NUEVO (no PRODUCTO): el PRODUCTO vacío no se reporta,
      # y el PRODUCTO_NUEVO ausente de la fila sí.
      expect(productos.vacios(%w[PRODUCTO_NUEVO])).to eq(['Producto nuevo (elemento 1)'])
    end
  end
end
