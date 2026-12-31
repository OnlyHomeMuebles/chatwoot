# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Helic3::Catalogo::SeederService do
  let(:account) { create(:account) }
  let(:service) { described_class.new(account) }

  it 'siembra los catalogos completos del diseno validado' do
    resumen = service.sembrar!

    expect(resumen).to eq(
      categorias: 6, tipos: 5, etapas_pqr: 3, motivos_pqr: 7, resultados: 7,
      motivos_garantia: 5, detalles_tipificados: 31, procesos_garantia: 7,
      coberturas_ciudad: 10, parametros: 33, formatos: 4, plantillas_correo: 7
    )
  end

  it 'precarga el formato sugerido por proceso, salvo entrega_producto (N1 Jhan)' do
    service.sembrar!

    visita = Helic3::Catalogo::ProcesoGarantia.find_by!(account: account, codigo: 'visita_tecnica')
    entrega = Helic3::Catalogo::ProcesoGarantia.find_by!(account: account, codigo: 'entrega_producto')
    formato_visita = Helic3::Catalogo::Formato.find_by!(account: account, codigo: 'visita_tecnica')

    expect(visita.formato_sugerido).to eq(formato_visita)
    # entrega_producto -> No. 2 queda sin precargar hasta que Karen lo confirme.
    expect(entrega.formato_sugerido_id).to be_nil
  end

  # PRM: los mensajes del agente son largos (>255), asi que necesitan la columna
  # `valor` como text (migracion 20261002110000). Este test lo prueba de punta a
  # punta: si la columna siguiera siendo string, el seeder reventaria aqui.
  it 'siembra los mensajes largos del agente (requiere valor como texto)' do
    service.sembrar!

    msg = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'mensaje_recoleccion')
    expect(msg.valor.length).to be > 255
    expect(msg.valor).to include('Recolección de producto')
  end

  it 'se ejecuta dos veces seguidas sin generar duplicados' do
    primera = service.sembrar!
    segunda = described_class.new(account).sembrar!

    expect(segunda).to eq(primera)
  end

  it 'no pisa las ediciones hechas por consola (criterio 7 de CAT-02)' do
    service.sembrar!
    proceso = Helic3::Catalogo::ProcesoGarantia.find_by!(account: account, codigo: 'reparacion_fabrica')
    proceso.update!(plazo_dias_habiles: 12)

    described_class.new(account).sembrar!

    expect(proceso.reload.plazo_dias_habiles).to eq(12)
  end

  # SIE-01 (CA5): parte de lo que Samuel creo a mano en el CRM desplegado. Si las
  # categorias manuales usan los codigos de la semilla, la siembra completa las que
  # faltan y crea los motivos (que las referencian por codigo) sin error.
  it 'completa lo que falta cuando ya hay categorias creadas a mano con el codigo de la semilla' do
    Helic3::Catalogo::Categoria.create!(account: account, codigo: 'garantia', nombre: 'Garantía', posicion: 0)
    Helic3::Catalogo::Categoria.create!(account: account, codigo: 'servicio', nombre: 'Servicio', posicion: 1)

    expect { service.sembrar! }.not_to raise_error
    expect(Helic3::Catalogo::Categoria.where(account: account).count).to eq(6)
    expect(Helic3::Catalogo::MotivoPqr.where(account: account).count).to eq(7)
  end

  # SIE-01 (CA7): si la tabla de un catalogo todavia no existe (un ambiente atrasado
  # que corre la siembra antes de la migracion que crea esa tabla), se omite ese
  # catalogo con una advertencia y se siembra el resto, sin romper la migracion.
  it 'omite un catalogo cuya tabla aun no existe y siembra el resto' do
    allow(Helic3::Catalogo::DetalleTipificado).to receive(:table_exists?).and_return(false)
    allow(Rails.logger).to receive(:warn)

    resumen = service.sembrar!

    expect(resumen[:detalles_tipificados]).to eq(0)
    expect(resumen[:categorias]).to eq(6)
    expect(Rails.logger).to have_received(:warn).with(/helic3_catalogo_detalles_tipificados/)
  end

  it 'siembra los 7 motivos de PQR con su politica de garantia (frente D)' do
    service.sembrar!

    garantia = Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'garantia_producto')
    despacho = Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'error_despacho_entrega')
    retracto = Helic3::Catalogo::MotivoPqr.find_by!(account: account, codigo: 'retracto_compra')

    expect(garantia).to be_abre_garantia_siempre
    expect(despacho).to be_abre_garantia_segun_analisis
    expect(retracto).to be_abre_garantia_nunca
    expect(retracto.plazo_dias_habiles).to eq(5)
    expect(garantia.categoria.codigo).to eq('garantia')
  end

  it 'marca la aprobacion humana en los resultados que la exigen (frente C)' do
    service.sembrar!

    con_aprobacion = Helic3::Catalogo::Resultado.where(account: account, aprobacion_humana: true).pluck(:codigo)
    expect(con_aprobacion).to match_array(%w[procede_garantia no_procede_garantia retracto_aprobado])

    trasladada = Helic3::Catalogo::Resultado.find_by!(account: account, codigo: 'trasladada_otra_area')
    expect(trasladada.cierra_pqr).to be(false)
  end

  it 'siembra todos los resultados exigiendo admin por defecto (RES-01, respuesta Jhan)' do
    service.sembrar!

    requiere_admin = Helic3::Catalogo::Resultado.where(account: account).pluck(:requiere_admin)
    expect(requiere_admin).to all(be(true))
  end

  it 'siembra las 3 etapas del mockup: nuevo, en_gestion, solucionado' do
    service.sembrar!

    codigos = Helic3::Catalogo::EtapaPqr.where(account: account).order(:posicion).pluck(:codigo)
    expect(codigos).to eq(%w[nuevo en_gestion solucionado])
  end

  it 'deja a Solucionado como la unica etapa que detiene el reloj legal' do
    service.sembrar!

    detienen = Helic3::Catalogo::EtapaPqr.where(account: account, detiene_reloj: true).pluck(:codigo)
    expect(detienen).to eq(['solucionado'])
  end

  it 'marca a Nuevo como la unica etapa inicial (con la que nace una PQR)' do
    service.sembrar!

    iniciales = Helic3::Catalogo::EtapaPqr.where(account: account, inicial: true).pluck(:codigo)
    expect(iniciales).to eq(['nuevo'])
  end

  it 'asigna el plazo legal de 15 dias a peticion, queja y reclamo' do
    service.sembrar!

    plazos = Helic3::Catalogo::Tipo.where(account: account).pluck(:codigo, :plazo_dias_habiles).to_h
    expect(plazos).to include('peticion' => 15, 'queja' => 15, 'reclamo' => 15,
                              'sugerencia' => nil, 'felicitacion' => nil)
  end

  it 'parametriza la regla de los 30 dias como dato (criterio 7 de CAT-01)' do
    service.sembrar!

    reparacion = Helic3::Catalogo::MotivoGarantia.find_by!(account: account, codigo: 'reparacion_primera_entrega')
    calidad = Helic3::Catalogo::MotivoGarantia.find_by!(account: account, codigo: 'calidad_producto_comprado')

    expect(reparacion).to have_attributes(regla: 'dias_desde_entrega_maximo', parametro_dias: 30)
    expect(calidad).to have_attributes(regla: 'dias_desde_entrega_minimo', parametro_dias: 31)
  end

  it 'siembra el detalle tipificado como catalogo autonomo, sin motivo (frente A)' do
    service.sembrar!

    chapilla = Helic3::Catalogo::DetalleTipificado.find_by!(account: account, codigo: 'chapilla_leventada')
    expect(chapilla.motivo_garantia).to be_nil
    expect(chapilla.nombre).to eq('Chapilla levantada')
  end

  it 'siembra los 7 estados de producto con los plazos confirmados' do
    service.sembrar!

    plazos = Helic3::Catalogo::ProcesoGarantia.where(account: account)
                                              .pluck(:codigo, :plazo_dias_habiles).to_h
    expect(plazos).to include('visita_tecnica' => 8, 'recoleccion' => 15, 'cambio_producto' => 20,
                              'garantia_negada' => nil, 'reparacion_fabrica' => nil)
  end

  it 'marca como terminales solo los desenlaces finales del producto' do
    service.sembrar!

    terminales = Helic3::Catalogo::ProcesoGarantia.where(account: account, es_terminal: true).pluck(:codigo)
    expect(terminales).to match_array(%w[entrega_producto devolucion_dinero garantia_negada])
  end

  it 'define el origen de la ruta segun la cobertura tecnica de la ciudad' do
    service.sembrar!

    cali = Helic3::Catalogo::CoberturaCiudad.find_by!(account: account, codigo: 'cali')
    bogota = Helic3::Catalogo::CoberturaCiudad.find_by!(account: account, codigo: 'bogota')

    expect(cali).to have_attributes(tecnico_propio: true, origen_ruta: 'visita_tecnica')
    expect(bogota).to have_attributes(tecnico_propio: false, origen_ruta: 'recoleccion')
  end

  # CIU-05: cada cobertura se liga a su municipio del catálogo DANE, por código DANE
  # explícito (no por nombre: "Cali" no se llama igual que "Santiago de Cali", y hay dos
  # "Armenia"). Así la cobertura de una garantía se resuelve por municipio_id, sin textos.
  describe 'liga cada cobertura a su municipio del catálogo DANE (CIU-05)' do
    # cada ciudad de cobertura con su municipio DANE. Las dos trampas: Armenia es la del
    # Quindío (63001), no la de Antioquia (05059); y la cobertura "Cali" liga al municipio
    # "Santiago de Cali" (76001), de nombre distinto.
    let(:municipios_dane) do
      [
        { cobertura: 'Armenia', dane: '63001', nombre: 'Armenia', depto: '63' },
        { cobertura: 'Manizales', dane: '17001', nombre: 'Manizales', depto: '17' },
        { cobertura: 'Pereira', dane: '66001', nombre: 'Pereira', depto: '66' },
        { cobertura: 'Cali', dane: '76001', nombre: 'Santiago de Cali', depto: '76' },
        { cobertura: 'Bogotá', dane: '11001', nombre: 'Bogotá, D.C.', depto: '11' },
        { cobertura: 'Ibagué', dane: '73001', nombre: 'Ibagué', depto: '73' },
        { cobertura: 'Palmira', dane: '76520', nombre: 'Palmira', depto: '76' },
        { cobertura: 'Popayán', dane: '19001', nombre: 'Popayán', depto: '19' },
        { cobertura: 'Neiva', dane: '41001', nombre: 'Neiva', depto: '41' },
        { cobertura: 'Buenaventura', dane: '76109', nombre: 'Buenaventura', depto: '76' }
      ]
    end

    before do
      deptos = {}
      municipios_dane.each do |m|
        depto = deptos[m[:depto]] ||= Helic3::Departamento.create!(codigo_dane: m[:depto], nombre: "Depto #{m[:depto]}")
        Helic3::Municipio.create!(codigo_dane: m[:dane], nombre: m[:nombre], departamento: depto)
      end
      # distractor: la OTRA Armenia (Antioquia), para probar que no se liga a esta.
      antioquia = Helic3::Departamento.create!(codigo_dane: '05', nombre: 'Antioquia')
      Helic3::Municipio.create!(codigo_dane: '05059', nombre: 'Armenia', departamento: antioquia)
    end

    it 'liga las 10 coberturas a su municipio por código DANE (CA2)' do
      service.sembrar!

      municipios_dane.each do |m|
        cob = Helic3::Catalogo::CoberturaCiudad.find_by!(account: account, nombre: m[:cobertura])
        expect(cob.municipio&.codigo_dane).to eq(m[:dane]),
                                              "#{m[:cobertura]} quedó ligada a #{cob.municipio&.codigo_dane || 'nil'}, esperaba #{m[:dane]}"
      end
    end

    it 'liga Armenia al municipio del Quindío (63001), no al de Antioquia (05059)' do
      service.sembrar!

      armenia = Helic3::Catalogo::CoberturaCiudad.find_by!(account: account, nombre: 'Armenia')
      expect(armenia.municipio.codigo_dane).to eq('63001')
    end

    it 'liga la cobertura "Cali" al municipio "Santiago de Cali" (76001), de nombre distinto' do
      service.sembrar!

      cali = Helic3::Catalogo::CoberturaCiudad.find_by!(account: account, nombre: 'Cali')
      expect(cali.municipio.nombre).to eq('Santiago de Cali')
    end
  end

  it 'marca a Informacion como la unica categoria sin radicado (EXP-01)' do
    service.sembrar!

    sin_radicado = Helic3::Catalogo::Categoria.where(account: account, genera_radicado: false).pluck(:codigo)
    expect(sin_radicado).to eq(['informacion'])
  end

  it 'siembra los parametros de operacion del addendum (frente B)' do
    service.sembrar!

    total = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'plazo_total_garantia')
    umbral = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'umbral_confianza_agente')
    direccion = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'exigir_direccion_confirmada')

    expect(total.valor_entero).to eq(30)
    expect(total.unidad).to eq('dias_habiles')
    expect(umbral.valor_entero).to eq(85)
    expect(direccion.valor_booleano).to be(true)
  end

  # H3A-12 / B2: la bandera de agentes editables se siembra APAGADA, para que se
  # pueda prender desde el panel (update) sin un INSERT por consola.
  it 'siembra la bandera agentes_desde_bd apagada por defecto' do
    service.sembrar!

    flag = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'agentes_desde_bd')
    expect(flag.unidad).to eq('booleano')
    expect(flag.valor_booleano).to be(false)
    expect(Helic3::Agents::FeatureFlag.agentes_desde_bd?(account)).to be(false)
  end

  # SIE-01 (CA8): si alguien prendio agentes_desde_bd desde el panel, re-sembrar no
  # la vuelve a false. Asi la migracion de siembra no cambia el comportamiento del
  # bot en ese mismo despliegue.
  it 'no cambia agentes_desde_bd si ya estaba prendida' do
    service.sembrar!
    flag = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'agentes_desde_bd')
    flag.update!(valor: 'true')

    described_class.new(account).sembrar!

    expect(flag.reload.valor_booleano).to be(true)
  end

  it 'siembra los cinco umbrales del semaforo y la autonomia (PRM-01, criterio 3)' do
    service.sembrar!

    esperados = {
      'umbral_verde_garantia' => %w[15 dias_habiles],
      'umbral_amarillo_garantia' => %w[5 dias_habiles],
      'umbral_verde_pqr' => %w[8 dias_habiles],
      'umbral_amarillo_pqr' => %w[3 dias_habiles],
      'autonomia_radicar_pqr' => %w[propone texto]
    }
    esperados.each do |clave, (valor, unidad)|
      parametro = Helic3::Catalogo::Parametro.find_by!(account: account, clave: clave)
      expect(parametro).to have_attributes(valor: valor, unidad: unidad)
    end
  end

  it 'todavia no siembra los parametros de radicado de garantia (PRM-01, criterio 4)' do
    service.sembrar!

    %w[radicado_garantia_prefijo radicado_garantia_inicio].each do |clave|
      expect(Helic3::Catalogo::Parametro.find_by(account: account, clave: clave)).to be_nil
    end
  end

  it 'acepta la unidad texto de autonomia_radicar_pqr (PRM-01, criterio 5)' do
    service.sembrar!

    autonomia = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'autonomia_radicar_pqr')
    expect(autonomia).to be_valid
    expect(autonomia.unidad).to eq('texto')
  end

  it 'respeta un umbral editado por consola en la segunda siembra (PRM-01, criterio 2)' do
    service.sembrar!
    umbral = Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'umbral_verde_pqr')
    umbral.update!(valor: '10')

    described_class.new(account).sembrar!

    expect(umbral.reload.valor).to eq('10')
  end

  # COR-01: 6 plantillas de correo por proceso + 1 de cierre de caso.
  # garantia_negada no tiene correo hasta que Karen la cree (D2).
  it 'siembra las 6 plantillas de correo por proceso mas la de cierre de caso' do
    service.sembrar!

    por_proceso = Helic3::PlantillaCorreo.where(account: account, disparador: 'proceso_garantia')
                                         .joins(:proceso_garantia).pluck('helic3_catalogo_procesos_garantia.codigo')
    expect(por_proceso).to match_array(%w[visita_tecnica recoleccion reparacion_fabrica cambio_producto
                                          entrega_producto devolucion_dinero])
    expect(Helic3::PlantillaCorreo.where(account: account, disparador: 'cierre_caso').count).to eq(1)
    expect(Helic3::PlantillaCorreo.joins(:proceso_garantia)
                                  .where(helic3_catalogo_procesos_garantia: { codigo: 'garantia_negada' })).to be_none
  end

  it 'los marcadores de las plantillas de correo sembradas son todos conocidos' do
    service.sembrar!

    expect(Helic3::PlantillaCorreo.where(account: account).to_a).to all(be_valid)
  end

  # Revision Jhan (PR #151): la tabla del documento COR aplano los parrafos al
  # pasarla a texto; Helic3::Correos::Renderizar (COR-02) solo abre un <p> por
  # cada "\n\n", asi que un cuerpo sin ese salto le llega al cliente como un
  # solo bloque. El renderer vive en COR-02, no en esta rama: aqui se verifica
  # el salto de parrafo en el texto crudo que siembra esta migracion.
  it 'cada cuerpo sembrado (proceso y cierre de caso) tiene al menos un salto de parrafo' do
    service.sembrar!

    cuerpos = Helic3::PlantillaCorreo.where(account: account).pluck(:cuerpo)
    expect(cuerpos.size).to eq(7) # 6 por proceso + cierre de caso
    expect(cuerpos).to all(include("\n\n"))
  end

  it 'siembra remitente, firma y sitio web del correo; no inventa redes ni logo (Parametro exige valor)' do
    service.sembrar!

    expect(Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'correo_remitente').valor).to eq('Only Home')
    expect(Helic3::Catalogo::Parametro.find_by!(account: account, clave: 'correo_sitio_web').valor)
      .to eq('https://www.onlymuebles.com')
    %w[correo_url_facebook correo_url_instagram correo_url_tiktok correo_logo_url correo_destino_pruebas].each do |clave|
      expect(Helic3::Catalogo::Parametro.find_by(account: account, clave: clave)).to be_nil
    end
  end

  it 'siembra la bandeja de envio y el interruptor de correos apagado (COR-06)' do
    service.sembrar!

    parametros = Helic3::Catalogo::Parametro.where(account: account)
    expect(parametros.find_by!(clave: 'bandeja_correo').valor).to eq('crm@onlyhome.co')
    expect(parametros.find_by!(clave: 'correos_cliente_activos').valor_booleano).to be(false)
  end

  it 'no pisa el asunto de una plantilla de correo editada por Karen en la segunda siembra' do
    service.sembrar!
    plantilla = Helic3::PlantillaCorreo.joins(:proceso_garantia)
                                       .find_by!(helic3_catalogo_procesos_garantia: { codigo: 'visita_tecnica' })
    plantilla.update!(asunto: 'Asunto editado por Karen')

    described_class.new(account).sembrar!

    expect(plantilla.reload.asunto).to eq('Asunto editado por Karen')
  end

  # COR-08: desde COR-07 un correo se elimina o cambia de disparador en el
  # panel. sembrar! corre en cada migracion de siembra y no debe deshacerlo.
  it 'no vuelve a sembrar el correo de un proceso que se elimino (COR-08)' do
    service.sembrar!
    Helic3::PlantillaCorreo.joins(:proceso_garantia)
                           .find_by!(helic3_catalogo_procesos_garantia: { codigo: 'recoleccion' }).destroy!

    resumen = described_class.new(account).sembrar!

    expect(resumen[:plantillas_correo]).to eq(6)
    expect(Helic3::PlantillaCorreo.joins(:proceso_garantia)
                                  .where(helic3_catalogo_procesos_garantia: { codigo: 'recoleccion' })).to be_none
  end

  it 'no vuelve a sembrar el correo de cierre de caso que se elimino (COR-08)' do
    service.sembrar!
    Helic3::PlantillaCorreo.find_by!(account: account, disparador: 'cierre_caso').destroy!

    described_class.new(account).sembrar!

    expect(Helic3::PlantillaCorreo.where(account: account, disparador: 'cierre_caso')).to be_none
    expect(Helic3::PlantillaCorreo.where(account: account).count).to eq(6)
  end

  it 'no recrea el correo del proceso original cuando se le cambio el disparador (COR-08)' do
    service.sembrar!
    negada = Helic3::Catalogo::ProcesoGarantia.find_by!(account: account, codigo: 'garantia_negada')
    plantilla = Helic3::PlantillaCorreo.joins(:proceso_garantia)
                                       .find_by!(helic3_catalogo_procesos_garantia: { codigo: 'visita_tecnica' })
    plantilla.update!(proceso_garantia: negada)

    described_class.new(account).sembrar!

    expect(Helic3::PlantillaCorreo.where(account: account).count).to eq(7)
    expect(Helic3::PlantillaCorreo.joins(:proceso_garantia)
                                  .where(helic3_catalogo_procesos_garantia: { codigo: 'visita_tecnica' })).to be_none
    expect(plantilla.reload.proceso_garantia).to eq(negada)
  end

  # FMT-14: desde FMT-14 un admin elimina un formato sin uso (incluidos los 4 de
  # fabrica). sembrar! corre en cada migracion de siembra y no debe recrearlo;
  # mismo criterio que COR-08 con las plantillas de correo.
  it 'no vuelve a sembrar un formato que se elimino (FMT-14)' do
    service.sembrar!
    formato = Helic3::Catalogo::Formato.find_by!(account: account, codigo: 'cumplimiento_mercancia_reparada')
    formato.update!(activo: false) # solo un formato desactivado se elimina (FMT-09)
    formato.destroy!

    resumen = described_class.new(account).sembrar!

    expect(resumen[:formatos]).to eq(3)
    expect(Helic3::Catalogo::Formato.where(account: account, codigo: 'cumplimiento_mercancia_reparada')).to be_none
  end

  # mismo criterio que "completa lo que falta" para categorias: si el proceso de
  # un codigo no existe en la cuenta, la plantilla de correo se omite (con
  # advertencia) en vez de reventar la migracion.
  it 'omite la plantilla de un proceso que no existe en la cuenta, y siembra el resto' do
    allow(Helic3::Catalogo::ProcesoGarantia).to receive(:find_by).and_call_original
    allow(Helic3::Catalogo::ProcesoGarantia).to receive(:find_by)
      .with(account: account, codigo: 'visita_tecnica').and_return(nil)
    allow(Rails.logger).to receive(:warn)

    resumen = service.sembrar!

    expect(resumen[:plantillas_correo]).to eq(6)
    expect(Helic3::PlantillaCorreo.joins(:proceso_garantia)
                                  .where(helic3_catalogo_procesos_garantia: { codigo: 'visita_tecnica' })).to be_none
    expect(Rails.logger).to have_received(:warn).with(/visita_tecnica/)
  end
end
