# frozen_string_literal: true

# CIU-05: liga cada cobertura de ciudad a su municipio del catálogo DANE, para que
# la cobertura de una garantía se resuelva por `municipio_id` del caso (y no comparando
# textos de ciudad, que es frágil: "Cali" vs "Santiago de Cali", y dos "Armenia"). La
# columna es opcional: una cuenta sin catálogo DANE sembrado deja la cobertura sin
# municipio hasta que el seeder la ligue.
class AgregaMunicipioACoberturasCiudad < ActiveRecord::Migration[7.2]
  def change
    add_reference :helic3_catalogo_coberturas_ciudad, :municipio,
                  null: true,
                  foreign_key: { to_table: :helic3_municipios },
                  index: { name: 'idx_h3cat_coberturas_municipio' }
  end
end
