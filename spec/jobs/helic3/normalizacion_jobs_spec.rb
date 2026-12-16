# frozen_string_literal: true

require 'rails_helper'

# CIU-03: los jobs solo mueven a Sidekiq el trabajo de normalizar/revertir; la lógica (estados,
# transacción, idempotencia) vive en Aplicador/Reversor, que tienen sus propios specs. Aquí se
# verifica el wiring: que cada job delegue en su servicio con los argumentos correctos.
RSpec.describe 'Helic3 · Jobs de normalización de ciudades' do
  let(:account) { create(:account) }
  let(:corrida) { Helic3::Normalizacion::Corrida.create!(account: account, estado: 'aplicando') }

  describe Helic3::NormalizarCiudadesJob do
    it 'delega en el Aplicador con la corrida y las decisiones' do
      decisiones = { 'BOGOTA' => 11_001 }
      expect(Helic3::Normalizacion::Aplicador).to receive(:aplicar).with(corrida, decisiones)

      described_class.perform_now(corrida, decisiones)
    end
  end

  describe Helic3::RevertirNormalizacionJob do
    it 'delega en el Reversor con la corrida' do
      expect(Helic3::Normalizacion::Reversor).to receive(:revertir).with(corrida)

      described_class.perform_now(corrida)
    end
  end
end
