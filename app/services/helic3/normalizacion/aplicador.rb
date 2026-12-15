# frozen_string_literal: true

# CIU-03: aplica las decisiones de la pantalla (valor de ciudad -> municipio_id) sobre una corrida
# que el controller ya creo. Por cada valor con municipio asignado: guarda el alias (para que la
# proxima sea automatico) y reescribe las fichas con ese valor (ciudad = nombre oficial,
# municipio_id), registrando cada una para revertir. Idempotente: una ficha que ya quedo con ese
# municipio y ese nombre no se vuelve a tocar (CA#6). Un valor sin municipio (nil) se deja como
# esta. Todo en una transaccion: si algo falla, la corrida queda 'fallida' y nada se modifica.
module Helic3::Normalizacion::Aplicador
  module_function

  # @param corrida [Helic3::Normalizacion::Corrida] ya creada, con su account
  # @param decisiones [Hash] valor_de_ciudad => municipio_id (nil/"" lo deja sin asignar)
  # @return [Helic3::Normalizacion::Corrida]
  def aplicar(corrida, decisiones)
    account = corrida.account
    tocadas = 0

    ActiveRecord::Base.transaction do
      decisiones.each do |valor, municipio_id|
        municipio = municipio_id.present? ? Helic3::Municipio.find_by(id: municipio_id) : nil
        next if municipio.nil?

        guardar_alias(valor, municipio)
        tocadas += aplicar_a_fichas(corrida, account, valor, municipio)
      end
      asignados = decisiones.count { |_valor, municipio_id| municipio_id.present? }
      corrida.update!(estado: 'completada',
                      conteos: { fichas_tocadas: tocadas, valores_asignados: asignados,
                                 valores_sin_asignar: decisiones.size - asignados })
    end

    corrida
  rescue StandardError => e
    corrida.update!(estado: 'fallida', mensaje_error: e.message)
    raise
  end

  # Deja el texto original como alias del municipio, sin pisar un alias ya existente.
  def guardar_alias(valor, municipio)
    norm = Helic3::Municipios::Resolver.normalizar(valor)
    return if norm.blank?

    Helic3::MunicipioAlias.find_or_create_by!(alias_normalizado: norm) { |a| a.municipio = municipio }
  end

  # @return [Integer] cuantas fichas se tocaron de verdad.
  def aplicar_a_fichas(corrida, account, valor, municipio)
    tocadas = 0
    Helic3::TicketDato.where(account: account, ciudad: valor).find_each do |ficha|
      next if ficha.municipio_id == municipio.id && ficha.ciudad == municipio.nombre

      # Guardamos el estado ANTERIOR (ciudad y municipio) para poder revertir exacto (CA#5).
      corrida.cambios.create!(ticket_dato: ficha, ciudad_anterior: ficha.ciudad,
                              municipio_anterior_id: ficha.municipio_id)
      # update_columns (no update!): un cambio administrativo no debe mover updated_at, o MIG-02
      # creería que el caso se editó tras migrar y se negaría a revertirlo (RevertirCorrida#modificado?).
      ficha.update_columns(ciudad: municipio.nombre, municipio_id: municipio.id)
      tocadas += 1
    end
    tocadas
  end
end
