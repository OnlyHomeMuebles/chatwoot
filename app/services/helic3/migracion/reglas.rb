# frozen_string_literal: true

# Regla única del estado de un caso migrado (MIG-01, revisión de Jhan 1.5): define
# cuándo una garantía migrada queda ABIERTA. La usan el lector (para anotar y marcar el
# caso) y Catalogos (para elegir el proceso del ítem), de modo que la regla viva en un
# solo lugar en vez de repetir ETAPAS_ABIERTAS.
module Helic3::Migracion::Reglas
  module_function

  # Abierta = Nuevo  o  (En gestión SIN fecha de finalización). Todo lo demás cierra
  # (Solucionado, o En gestión CON fecha de finalización).
  def abierta?(caso)
    return true if nuevo?(caso)

    normalizar(caso[:etapa_caso]) == 'en gestion' && caso[:fecha_finalizacion].blank?
  end

  def nuevo?(caso)
    normalizar(caso[:etapa_caso]) == 'nuevo'
  end

  def normalizar(texto)
    texto.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, '').downcase.strip.gsub(/\s+/, ' ')
  end
end
