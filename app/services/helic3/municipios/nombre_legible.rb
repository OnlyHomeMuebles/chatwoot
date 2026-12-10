# frozen_string_literal: true

# CIU-01: convierte el nombre en mayusculas del archivo del DANE (SANTIAGO DE
# CALI) a forma legible (Santiago de Cali), porque el nombre va tal cual en los
# formatos PDF y los correos. titleize de Rails no sirve: pone "De" en mayuscula
# y rompe las siglas. Super Admin corrige a mano los pocos que salgan raros.
module Helic3::Municipios::NombreLegible
  # Preposiciones y conjunciones que van en minuscula (salvo al inicio).
  MINUSCULAS = %w[de del la las los y e].freeze
  # Siglas que se conservan en mayuscula completa.
  SIGLAS = ['D.C.', 'D.T.'].freeze

  def self.call(nombre_dane)
    palabras = nombre_dane.to_s.strip.split(/\s+/)
    palabras.each_with_index.map { |palabra, i| legible(palabra, i.zero?) }.join(' ')
  end

  def self.legible(palabra, primera)
    return palabra.upcase if SIGLAS.include?(palabra.upcase)

    base = palabra.downcase
    return base if !primera && MINUSCULAS.include?(base)

    base.sub(/\A\p{L}/, &:upcase)
  end
end
