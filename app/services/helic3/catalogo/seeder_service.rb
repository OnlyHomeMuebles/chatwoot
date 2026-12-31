# Siembra los catalogos de clasificacion (CAT-01) y su cierre (CAT-02) con
# los valores del diseno validado con Only Home (asignacion del 21/08 y
# addendum del 24/08) y del correo del area del 04/08.
#
# Idempotente y respetuosa (criterio 7 de CAT-02): la llave natural es el
# codigo/clave por cuenta; si la fila YA existe, la semilla NO la toca — las
# ediciones hechas por consola son fuente de verdad despues de la creacion.
# El indice unico de cada tabla es la red de seguridad final.
#
# Los nombres del correo se conservan LITERALES como los escribio el area
# (incluidas posibles erratas como "Productos decolorado"): corregirlos sin
# confirmacion seria resolver por cuenta propia. "Chapilla levantada" ya se
# corrigio (MIG-01, requisito 8) conservando su codigo original.
#
# Lo que sigue sin confirmar esta en app/models/helic3/catalogo/PENDIENTES.md.
#
# rubocop:disable Metrics/ClassLength -- la longitud la dominan las constantes de
# datos validados con Only Home (catalogos y mensajes del agente), que viven junto
# al seeder a proposito; partirlas en otra clase solo por el conteo no aporta claridad.
class Helic3::Catalogo::SeederService
  # codigos explicitos (no derivados del nombre): los motivos de PQR los
  # referencian, y un ajuste de redaccion del nombre no debe romper la semilla
  CATEGORIAS = [
    { nombre: 'Garantía', codigo: 'garantia' },
    { nombre: 'Servicio', codigo: 'servicio' },
    { nombre: 'Comercial', codigo: 'comercial' },
    { nombre: 'Logística', codigo: 'logistica' },
    { nombre: 'Facturación', codigo: 'facturacion' },
    # Informacion no genera radicado ni plazo (EXP-01): el expediente se crea
    # para conservar historial, sin numero visible y fuera del conteo SIC.
    { nombre: 'Información', codigo: 'informacion', genera_radicado: false }
  ].freeze

  # plazo legal por tipo (addendum 24/08): P, Q y R responden en 15 dias
  # habiles; sugerencia y felicitacion no tienen plazo legal (null a proposito).
  # IND-26: derecho_peticion marca los tipos que cuenta por defecto la pestana
  # "Derechos de Peticion" de Indicadores.
  TIPOS = [
    { nombre: 'Petición', codigo: 'peticion', plazo_dias_habiles: 15, derecho_peticion: true },
    { nombre: 'Queja', codigo: 'queja', plazo_dias_habiles: 15 },
    { nombre: 'Reclamo', codigo: 'reclamo', plazo_dias_habiles: 15 },
    { nombre: 'Sugerencia', codigo: 'sugerencia' },
    { nombre: 'Felicitación', codigo: 'felicitacion' }
  ].freeze

  # Las 3 etapas del mockup (definidas con Karen, 19/10): Nuevo -> En gestion ->
  # Solucionado. La PQR nace en "Nuevo" (flag inicial). El reloj legal (addendum
  # 24/08): se resuelve cuando se INFORMA al cliente, no cuando el producto queda
  # arreglado; por eso lo detiene "Solucionado" (detiene_reloj). Todas visibles al
  # cliente. La etapa inicial se marca con el flag `inicial`, no por el texto del
  # codigo, para que Karen pueda renombrarla sin romper la radicacion.
  ETAPAS_PQR = [
    { nombre: 'Nuevo', codigo: 'nuevo', inicial: true },
    { nombre: 'En gestión', codigo: 'en_gestion' },
    { nombre: 'Solucionado', codigo: 'solucionado', detiene_reloj: true }
  ].freeze

  # los 7 motivos de PQR del diseno validado (addendum 24/08), con su
  # categoria, su politica de apertura de garantia y su plazo propio
  MOTIVOS_PQR = [
    { nombre: 'Garantía de producto', codigo: 'garantia_producto',
      categoria: 'garantia', abre_garantia: :siempre },
    { nombre: 'Error de despacho o entrega incompleta', codigo: 'error_despacho_entrega',
      categoria: 'logistica', abre_garantia: :segun_analisis },
    { nombre: 'Retracto de compra', codigo: 'retracto_compra',
      categoria: 'comercial', abre_garantia: :nunca, plazo_dias_habiles: 5 },
    { nombre: 'Estado del pedido o demora en la entrega', codigo: 'estado_pedido_demora',
      categoria: 'logistica', abre_garantia: :nunca },
    { nombre: 'Facturación o cobro', codigo: 'facturacion_cobro',
      categoria: 'facturacion', abre_garantia: :nunca },
    { nombre: 'Atención y asesoría en la venta', codigo: 'atencion_asesoria_venta',
      categoria: 'servicio', abre_garantia: :nunca },
    { nombre: 'Información de productos, tiendas u horarios', codigo: 'informacion_general',
      categoria: 'informacion', abre_garantia: :nunca }
  ].freeze

  # los 7 resultados del diseno validado (addendum 24/08). aprobacion_humana:
  # negar una garantia o aprobar un retracto (mueve dinero) exige persona.
  # procede_garantia tambien la exige: abrir garantia implica costo y no debe
  # quedar en manos del agente solo (supuesto; pendiente que Pedro defina que
  # motivos podrian abrirse sin revision -> motivo_pqr.abre_garantia siempre).
  RESULTADOS = [
    { nombre: 'Procede garantía', codigo: 'procede_garantia', cierra_pqr: true, abre_garantia: true, aprobacion_humana: true },
    { nombre: 'No procede garantía', codigo: 'no_procede_garantia', cierra_pqr: true, aprobacion_humana: true },
    { nombre: 'Resuelta con información', codigo: 'resuelta_informacion', cierra_pqr: true },
    { nombre: 'Resuelta con cambio directo', codigo: 'resuelta_cambio_directo', cierra_pqr: true },
    { nombre: 'Retracto aprobado', codigo: 'retracto_aprobado', cierra_pqr: true, aprobacion_humana: true },
    { nombre: 'Desistimiento del cliente', codigo: 'desistimiento_cliente', cierra_pqr: true },
    { nombre: 'Trasladada a otra área', codigo: 'trasladada_otra_area' }
  ].freeze

  # correo del area (04/08) + regla del criterio 7 de CAT-01: reparacion
  # aplica hasta 30 dias inclusive desde la entrega; calidad desde el dia 31
  MOTIVOS_GARANTIA = [
    { nombre: 'Error de pedido - tienda', codigo: 'error_pedido_tienda' },
    { nombre: 'Error de pedido - Logistica', codigo: 'error_pedido_logistica' },
    { nombre: 'Calidad - producto comprado', codigo: 'calidad_producto_comprado',
      regla: 'dias_desde_entrega_minimo', parametro_dias: 31 },
    { nombre: 'Reparación - primera entrega', codigo: 'reparacion_primera_entrega',
      regla: 'dias_desde_entrega_maximo', parametro_dias: 30 },
    { nombre: 'Devoluciones primera entrega', codigo: 'devoluciones_primera_entrega' }
  ].freeze

  # 31 detalles literales del correo. Catalogo AUTONOMO desde CAT-02 (frente
  # A): sin motivo asociado — el motivo lo decide la regla de fecha, no el
  # detalle. El PDF de asignacion hablaba de 28 detalles "acordados con
  # produccion": la diferencia con estos 31 sigue pendiente de conciliar.
  DETALLES_TIPIFICADOS = [
    'Referencia diferente a la solicitada', 'Referencia incorrecta', 'Falta de asesoría en la venta',
    'Producto roto en entrega', 'Entrega parcial', 'Falta de piezas o manuales', 'Entrega fuera de plazo',
    'Producto inestable / cojo', 'Producto desajustado', 'Producto fracturado o roto', 'Producto dilatado',
    'Herraje oxidado o defectuoso', 'Producto mal pintado', 'Chapilla levantada', 'Baja densidad de espuma',
    'Tela destemplada', 'Falla en acabados o alineación', 'Producto rayado', 'Producto sucio',
    'Variación en el tono', 'Tonos diferentes entre productos', 'Productos decolorado', 'Tela motosa',
    'Tela o madera diferente', 'Producto con mal olor', 'Producto con hongos, insectos, humedad',
    'Desiste de la garantía', 'Cambio de patas', 'Golpes y rayones', 'Enfermedad en madera', 'Descosidos'
  ].freeze

  # nombres corregidos despues de sembrados: conservan el codigo con que nacieron
  # para no duplicar la fila en las cuentas que ya los tienen.
  CODIGOS_HEREDADOS = { 'Chapilla levantada' => 'chapilla_leventada' }.freeze

  # los 7 estados de producto de la maquina de estados (insumos del Sprint 3,
  # lista del 19/08): el septimo es "Garantía negada", terminal desde el
  # dictamen. Terminales = entrega, devolucion de dinero y garantia negada
  # (el cambio de producto NO es terminal: termina en la entrega). El plazo
  # de "Reparación en fábrica" es dinamico (= saldo del presupuesto), por
  # eso queda null: lo resuelve PLZ-01.
  PROCESOS_GARANTIA = [
    { nombre: 'Visita técnica', codigo: 'visita_tecnica', plazo_dias_habiles: 8 },
    { nombre: 'Recolección', codigo: 'recoleccion', plazo_dias_habiles: 15 },
    { nombre: 'Reparación en fábrica', codigo: 'reparacion_fabrica' },
    { nombre: 'Cambio de producto', codigo: 'cambio_producto', plazo_dias_habiles: 20 },
    { nombre: 'Entrega de producto', codigo: 'entrega_producto', es_terminal: true },
    { nombre: 'Devolución de dinero', codigo: 'devolucion_dinero', es_terminal: true },
    { nombre: 'Garantía negada', codigo: 'garantia_negada', es_terminal: true }
  ].freeze

  # origen de la ruta (addendum 24/08): con tecnico propio la garantia
  # arranca en visita tecnica; sin tecnico, directo a recoleccion
  CIUDADES = %w[Armenia Manizales Pereira Cali Bogotá Ibagué Palmira Popayán Neiva Buenaventura].freeze
  CIUDADES_CON_TECNICO = %w[Armenia Manizales Pereira Cali].freeze

  # CIU-05: cada cobertura a su municipio DANE, explícito. No se cruza por nombre porque
  # es frágil: "Cali" no se llama igual que el municipio "Santiago de Cali" (76001), y hay
  # dos "Armenia" (queremos la del Quindío, 63001, no la de Antioquia 05059).
  COBERTURA_DANE = {
    'Armenia' => '63001', 'Manizales' => '17001', 'Pereira' => '66001', 'Cali' => '76001',
    'Bogotá' => '11001', 'Ibagué' => '73001', 'Palmira' => '76520', 'Popayán' => '19001',
    'Neiva' => '41001', 'Buenaventura' => '76109'
  }.freeze

  # parametros de operacion (addendum 24/08, frente B)
  PARAMETROS = [
    { clave: 'plazo_respuesta_pqr', valor: '15', unidad: 'dias_habiles' },
    { clave: 'plazo_total_garantia', valor: '30', unidad: 'dias_habiles' },
    { clave: 'meta_interna_garantia', valor: '15', unidad: 'dias' },
    { clave: 'plazo_retracto', valor: '5', unidad: 'dias_habiles' },
    { clave: 'amparo_garantia', valor: '12', unidad: 'meses' },
    { clave: 'minimo_visitas_ruta', valor: '5', unidad: 'cantidad' },
    { clave: 'umbral_confianza_agente', valor: '85', unidad: 'porcentaje' },
    { clave: 'exigir_direccion_confirmada', valor: 'true', unidad: 'booleano' },
    { clave: 'mostrar_solo_ticket_garantia', valor: 'true', unidad: 'booleano' },
    # ERP-14: vigencia del cache del ERP (helic3_erp_consultas). Editable desde el panel.
    { clave: 'erp_cache_horas', valor: '24', unidad: 'cantidad' },
    # ERP-05: meses hacia atras que se traen compras del ERP. Valor de negocio (se amarra al
    # periodo de garantia), editable desde el panel; lo lee el cache por cuenta.
    { clave: 'erp_meses_compras', valor: '12', unidad: 'meses' },
    # ERP-06/T2: ventana en la que una PQR recien respondida AUN bloquea una nueva
    # radicacion en el mismo hilo (cubre el doble expediente agente radica ->
    # resuelve -> radica). No existe la unidad "minutos" en UNIDADES, se usa
    # "cantidad" igual que erp_cache_horas. La lee Helic3::Casos::ExpedienteVigente.
    { clave: 'ventana_doble_radicacion_minutos', valor: '10', unidad: 'cantidad' },
    # H3A-12: bandera del runner de agentes editables. Apagada por defecto (L-09).
    # Se siembra aqui para que se pueda PRENDER desde el panel (update del parametro),
    # sin un INSERT por consola. La lee Helic3::Agents::FeatureFlag.
    { clave: 'agentes_desde_bd', valor: 'false', unidad: 'booleano' },
    # Umbrales del semaforo (PRM-01): los lee Helic3::PresupuestoGarantia via
    # Helic3::ParametrosGarantia. Sin ellos el semaforo no se puede calcular.
    # Garantia y autonomia van con valor definitivo; los de PQR (8 y 3) son
    # propuesta pendiente de confirmar con el tech lead antes de integrar.
    { clave: 'umbral_verde_garantia', valor: '15', unidad: 'dias_habiles' },
    { clave: 'umbral_amarillo_garantia', valor: '5', unidad: 'dias_habiles' },
    { clave: 'umbral_verde_pqr', valor: '8', unidad: 'dias_habiles' },
    { clave: 'umbral_amarillo_pqr', valor: '3', unidad: 'dias_habiles' },
    { clave: 'autonomia_radicar_pqr', valor: 'propone', unidad: 'texto' },
    { clave: 'autonomia_resolver_pqr', valor: 'propone', unidad: 'texto' },
    # AGT-07: apertura conforme a ley. Textos PROVISIONALES: Luisa valida el aviso y el
    # enlace antes de la demo. Viven en el catalogo, NUNCA en el prompt ni en el codigo.
    { clave: 'mensaje_bienvenida',
      valor: 'Hola, te damos la bienvenida a Only Home 💙 Con mucho gusto te ayudo.',
      unidad: 'texto' },
    { clave: 'aviso_datos_personales',
      valor: '[PROVISIONAL — validar con Luisa] Para atender tu caso vamos a tratar tus datos ' \
             'personales conforme a nuestra Política de Tratamiento de Datos. ¿Nos autorizas a continuar?',
      unidad: 'texto' },
    { clave: 'enlace_politica_datos', valor: 'https://www.onlyhome.co/politica-de-datos', unidad: 'texto' },
    # PRM: mensajes del agente por caso (personalizacion de Karen). Textos editables
    # desde el panel de Parametros. El nombre del asesor es VARIABLE (lo inyecta el
    # runtime): va como marcador «nombre». Los plazos de los textos (visita 12-15,
    # cambio 15) son los de Karen; difieren del catalogo de procesos (8 y 20) y se
    # conciliaran con Karen (son editables desde el panel; ver PENDIENTES.md).
    #
    # FASE 1 (solo almacenamiento): hoy NINGUN runtime los lee. Se siembran como
    # parametros editables para tenerlos listos; cablear el envio (que agente, en
    # que disparador) es un ticket aparte.
    { clave: 'mensaje_solicitud_datos',
      valor: 'Mucho gusto, mi nombre es «nombre» y seré tu asesor(a) para gestionar tu solicitud de ' \
             'garantía. Para iniciar el proceso, por favor envíanos: nombre completo, número de cédula, ' \
             'dirección completa y ciudad, número de contacto alterno, y una breve descripción del ' \
             'inconveniente. Adicionalmente, es requerido enviar: factura de compra y fotografías donde ' \
             'se evidencie claramente el inconveniente. Quedo atenta para ayudarte. 💙',
      unidad: 'texto' },
    { clave: 'mensaje_visita_tecnica',
      valor: 'Tu PQR N° ( ) ha sido aprobada para *Visita Técnica*. 🩵 Nuestro técnico especializado ' \
             'realizará la visita en un plazo de 12 a 15 días hábiles. Un día antes se comunicará para ' \
             'confirmar la cita, por lo que te pedimos estar pendiente de la llamada. En caso de no ' \
             'lograr contacto, la visita deberá ser reprogramada. ¡Estaremos atentos al proceso! 💙',
      unidad: 'texto' },
    { clave: 'mensaje_recoleccion',
      valor: 'Tu PQR N° ( ) ha sido aprobada para *Recolección de producto*. 🩵 La recolección se ' \
             'programará dentro de los próximos 15 días hábiles para su verificación en fábrica. Nos ' \
             'comunicaremos un día antes para confirmar; la llamada será desde un número terminado en ' \
             '83. El producto debe estar limpio al momento de la recolección. Solo se recogen los ' \
             'productos reportados en este momento. Feliz día 💙',
      unidad: 'texto' },
    { clave: 'mensaje_cambio_producto',
      valor: 'Tu PQR N° ( ) ha sido aprobada para *Cambio de Producto*. 🩵 El proceso de cambio se ' \
             'gestionará dentro de los próximos 15 días hábiles, teniendo en cuenta los tiempos de ' \
             'producción (fabricamos bajo pedido). Nos comunicaremos para coordinar los detalles del ' \
             'cambio; la llamada será desde un número terminado en 83. ¡Gracias por tu paciencia! 🩵',
      unidad: 'texto' },
    { clave: 'correo_retracto', valor: 'servicioalcliente@onlyhome.co', unidad: 'texto' },
    # COR-01: remitente y pie de los correos de cambio de proceso/cierre. Firma y
    # sitio web ya tienen texto confirmado (documento del ticket). Las redes
    # (correo_url_facebook/instagram/tiktok) y el logo (correo_logo_url) NO
    # tienen valor real todavia y Parametro exige valor presente (no admite
    # "vacio a proposito"), asi que no se siembran: Karen los crea desde
    # Catalogos (COR-04) cuando tenga el dato real, mismo criterio que
    # garantia_negada sin plantilla.
    # COR-06: la direccion sale de la bandeja conectada (bandeja_correo); el
    # remitente es solo el nombre visible: "Only Home <crm@onlyhome.co>".
    { clave: 'correo_remitente', valor: 'Only Home', unidad: 'texto' },
    { clave: 'bandeja_correo', valor: 'crm@onlyhome.co', unidad: 'texto' },
    # COR-06: interruptor general; nace apagado hasta probar en produccion.
    # correo_destino_pruebas (opcional) no se siembra: se crea solo para probar.
    { clave: 'correos_cliente_activos', valor: 'false', unidad: 'booleano' },
    { clave: 'correo_firma', valor: "Atentamente,\nDepartamento de Experiencia al Cliente - Only Home",
      unidad: 'texto' },
    { clave: 'correo_sitio_web', valor: 'https://www.onlymuebles.com', unidad: 'texto' },
    # IND-24: texto con que la migracion marca los productos sin nombre real. Indicadores
    # los deja fuera del ranking de productos (como el Dash CX con los vacios) y los
    # cuenta aparte; se identifican por este parametro, no por un texto en el codigo.
    { clave: 'producto_sin_registro', valor: 'Producto no registrado en la migración', unidad: 'texto' }
  ].freeze

  # COR-01: una plantilla de correo por proceso de garantia (el texto es
  # literal de Karen, igual que DETALLES_TIPIFICADOS). garantia_negada no
  # tiene correo: Karen la crea desde COR-04 cuando tenga el texto (D2).
  PLANTILLAS_CORREO = [
    { proceso: 'visita_tecnica',
      asunto: 'Tu PQR #{{RADICADO_PQR}} avanza a Visita Técnica',
      cuerpo: "Hola {{CLIENTE}},\n\n" \
              'Tu PQR # {{RADICADO_PQR}} avanza a **Visita Técnica**. Enviaremos a nuestro técnico a tu ' \
              "domicilio para evaluar y reparar en sitio si las condiciones lo permiten.\n\n" \
              'Mantente atento/a, nuestro equipo te contactará pronto por WhatsApp o llamada telefónica para ' \
              'coordinar la fecha de la visita.' },
    { proceso: 'recoleccion',
      asunto: 'Tu PQR #{{RADICADO_PQR}} avanza a Recolección',
      cuerpo: "Estimado/a {{CLIENTE}},\n\n" \
              '¡Buenas noticias! Tu PQR # {{RADICADO_PQR}} avanza al estado de **Recolección**. En los ' \
              "próximos días coordinaremos la recolección de tu producto para revisión en fábrica.\n\n" \
              'Mantente atento/a, nuestro equipo te contactará pronto por WhatsApp o llamada telefónica para ' \
              "coordinar la fecha de recolección.\n\n" \
              '¡Gracias por confiar en Only Home!' },
    { proceso: 'reparacion_fabrica',
      asunto: 'Tu producto ya está en fábrica · PQR #{{RADICADO_PQR}}',
      cuerpo: "Estimado/a {{CLIENTE}},\n\n" \
              "Actualización de tu PQR # {{RADICADO_PQR}}: ¡Tu producto ya está en fábrica para su reparación!\n\n" \
              'El tiempo estimado es de **10 días hábiles**. Te notificaremos el siguiente paso.' },
    { proceso: 'cambio_producto',
      asunto: 'Tu PQR #{{RADICADO_PQR}} fue aprobada para Cambio de Producto',
      cuerpo: "¡Excelentes noticias, {{CLIENTE}}!\n\n" \
              'Tu PQR # {{RADICADO_PQR}} fue aprobada para **Cambio de Producto**. Recogeremos el actual y ' \
              "entregaremos uno nuevo en \"mano a mano\" para tu comodidad.\n\n" \
              'Como fabricamos bajo pedido, toma **15 días hábiles** en producción. Mantente atento/a, te ' \
              'contactamos para coordinar la entrega de tu producto.' },
    { proceso: 'entrega_producto',
      asunto: 'Tu PQR #{{RADICADO_PQR}} está en Entrega de Producto',
      cuerpo: "¡Ya casi está, {{CLIENTE}}!\n\n" \
              'Tu PQR # {{RADICADO_PQR}} está en **Entrega de Producto**. Saldrá pronto de fábrica hacia tu ' \
              "domicilio.\n\n" \
              'Mantente atento/a, nuestro equipo te contactará pronto por WhatsApp o llamada telefónica para ' \
              "coordinar la entrega de tu producto.\n\n" \
              '¡Inspecciona todo al recibirlo!' },
    { proceso: 'devolucion_dinero',
      asunto: 'Tu PQR #{{RADICADO_PQR}} pasa a Devolución de Dinero',
      cuerpo: "Estimado/a {{CLIENTE}},\n\n" \
              'Tu PQR # {{RADICADO_PQR}} pasa a estado de **Devolución de Dinero**. Tu reembolso se efectuará ' \
              "en un tiempo de **15 días hábiles**.\n\n" \
              'Agradecemos tu comprensión y confianza.' }
  ].freeze

  PLANTILLA_CIERRE_CASO = {
    asunto: 'Finalizamos tu PQR #{{RADICADO_PQR}}',
    cuerpo: "¡Felicidades, {{CLIENTE}}!\n\n" \
            "Finalizamos tu PQR # {{RADICADO_PQR}} con éxito.\n\n" \
            "Si necesitas algo más, no dudes en contactarnos.\n\n" \
            '¡Gracias por ser parte de Only Home!'
  }.freeze

  # FMT-02: los 4 formatos de Karen como catalogo. El codigo es explicito (no derivado
  # del nombre) porque lo referencian las plantillas y la logica. Karen puede renombrar
  # o desactivar desde el admin; la semilla solo CREA (no pisa ediciones).
  FORMATOS = [
    { nombre: 'No. 2 · Cumplimiento — entrega de mercancía reparada', codigo: 'cumplimiento_mercancia_reparada' },
    { nombre: 'No. 3 · Visita de técnico',                            codigo: 'visita_tecnica' },
    { nombre: 'No. 5 · Recolección de productos',                     codigo: 'recoleccion_productos' },
    { nombre: 'No. 8 · Cumplimiento — cambio o devolución',           codigo: 'cumplimiento_cambio_devolucion' }
  ].freeze

  # FMT-04 (parte D): formato sugerido por proceso (codigo_proceso => codigo_formato).
  # Solo se precarga donde este vacio. 'entrega_producto' -> No. 2 NO se precarga: el
  # ticket lo marcaba "a confirmar con Karen" (N1 revision Jhan), asi que se deja sin
  # sugerencia hasta que ella lo confirme y lo asigne desde el admin de catalogos.
  # Reparacion en fabrica y garantia negada no sugieren formato.
  SUGERENCIA_FORMATO = {
    'visita_tecnica' => 'visita_tecnica',
    'recoleccion' => 'recoleccion_productos',
    'cambio_producto' => 'cumplimiento_cambio_devolucion',
    'devolucion_dinero' => 'cumplimiento_cambio_devolucion'
  }.freeze

  # IND-27: tiendas que el Excel de devoluciones escribe distinto a las facturas
  # (nombre alterno => nombre en "Desc. C.O."). Las que trae el codigo del Dash CX.
  ALIAS_CENTROS = {
    'CALI SUR' => 'OM CALI SUR',
    'AXM' => 'OM ARMENIA AXM',
    'ECCOMERS' => 'OM ECOMMERCE ARMENIA'
  }.freeze

  def initialize(account)
    @account = account
  end

  def sembrar!
    sembrar_con_atributos(Helic3::Catalogo::Categoria, CATEGORIAS)
    sembrar_con_atributos(Helic3::Catalogo::Tipo, TIPOS)
    sembrar_con_atributos(Helic3::Catalogo::EtapaPqr, ETAPAS_PQR)
    sembrar_motivos_pqr
    sembrar_con_atributos(Helic3::Catalogo::Resultado, RESULTADOS)
    sembrar_con_atributos(Helic3::Catalogo::MotivoGarantia, MOTIVOS_GARANTIA)
    sembrar_simple(Helic3::Catalogo::DetalleTipificado, DETALLES_TIPIFICADOS)
    sembrar_con_atributos(Helic3::Catalogo::ProcesoGarantia, PROCESOS_GARANTIA)
    sembrar_formatos
    sembrar_sugerencia_formato
    sembrar_coberturas
    sembrar_parametros
    sembrar_plantillas_correo
    sembrar_alias_centros
    resumen
  end

  private

  def sembrar_simple(modelo, nombres)
    return unless tabla_lista?(modelo)

    nombres.each_with_index do |nombre, indice|
      sembrar_fila(modelo, CODIGOS_HEREDADOS.fetch(nombre) { codigo_de(nombre) }, nombre: nombre, posicion: indice)
    end
  end

  def sembrar_con_atributos(modelo, filas)
    return unless tabla_lista?(modelo)

    filas.each_with_index do |fila, indice|
      atributos = fila.except(:codigo).merge(posicion: indice)
      sembrar_fila(modelo, fila[:codigo], atributos)
    end
  end

  def sembrar_motivos_pqr
    return unless tabla_lista?(Helic3::Catalogo::MotivoPqr)

    MOTIVOS_PQR.each_with_index do |fila, indice|
      categoria = Helic3::Catalogo::Categoria.find_by!(account: @account, codigo: fila[:categoria])
      atributos = fila.except(:codigo, :categoria).merge(posicion: indice, categoria: categoria)
      sembrar_fila(Helic3::Catalogo::MotivoPqr, fila[:codigo], atributos)
    end
  end

  # FMT-14: los 4 formatos de fabrica solo se siembran cuando la cuenta no tiene
  # NINGUNO (primera siembra). Desde FMT-14 un admin puede eliminar un formato sin
  # uso (incluidos los de fabrica); como sembrar! corre en cada migracion de siembra,
  # sin esta guarda el formato eliminado reapareceria en el siguiente deploy. Mismo
  # criterio que COR-08 con las plantillas de correo. Un formato de fabrica nuevo se
  # agrega desde el panel (FMT-06), no re-sembrando a cuentas que ya tienen formatos.
  def sembrar_formatos
    return if Helic3::Catalogo::Formato.table_exists? && Helic3::Catalogo::Formato.exists?(account: @account)

    sembrar_con_atributos(Helic3::Catalogo::Formato, FORMATOS)
  end

  # FMT-04 (parte D): precarga formato_sugerido en cada proceso SOLO si esta vacio,
  # para no pisar lo que Karen haya configurado desde el admin de catalogos.
  def sembrar_sugerencia_formato
    # guardas (B1 revision Jhan): si SIE-01 corre el seeder antes de que exista la
    # tabla de formatos o la columna formato_sugerido_id, salir sin tocar nada en vez
    # de reventar (NoMethodError/UndefinedTable) y tumbar el arranque.
    return unless Helic3::Catalogo::Formato.table_exists?
    return unless Helic3::Catalogo::ProcesoGarantia.column_names.include?('formato_sugerido_id')

    SUGERENCIA_FORMATO.each do |codigo_proceso, codigo_formato|
      proceso = Helic3::Catalogo::ProcesoGarantia.find_by(account: @account, codigo: codigo_proceso)
      next if proceso.nil? || proceso.formato_sugerido_id.present?

      formato = Helic3::Catalogo::Formato.find_by(account: @account, codigo: codigo_formato)
      proceso.update!(formato_sugerido: formato) if formato
    end
  end

  def sembrar_coberturas
    return unless tabla_lista?(Helic3::Catalogo::CoberturaCiudad)

    CIUDADES.each_with_index do |ciudad, indice|
      con_tecnico = CIUDADES_CON_TECNICO.include?(ciudad)
      sembrar_fila(Helic3::Catalogo::CoberturaCiudad, codigo_de(ciudad),
                   nombre: ciudad, posicion: indice, tecnico_propio: con_tecnico,
                   origen_ruta: con_tecnico ? 'visita_tecnica' : 'recoleccion')
    end
    ligar_coberturas_a_municipios
  end

  # CIU-05: liga cada cobertura sin municipio a su DANE. Idempotente (solo las vacías) y
  # no pisa una liga ya puesta (regla SIE-01: el seeder solo rellena huecos). Si el
  # municipio DANE no está sembrado aún, la cobertura queda sin ligar hasta la próxima.
  # Guarda tabla_lista? como los demás seeders: si helic3_municipios aún no existe
  # (arranque antes de CIU-01), no revienta el arranque.
  def ligar_coberturas_a_municipios
    return unless tabla_lista?(Helic3::Municipio)

    Helic3::Catalogo::CoberturaCiudad.where(account: @account, municipio_id: nil).find_each do |cob|
      dane = COBERTURA_DANE[cob.nombre]
      municipio = dane && Helic3::Municipio.find_by(codigo_dane: dane)
      cob.update!(municipio: municipio) if municipio
    end
  end

  def sembrar_parametros
    return unless tabla_lista?(Helic3::Catalogo::Parametro)

    PARAMETROS.each do |fila|
      next if Helic3::Catalogo::Parametro.exists?(account: @account, clave: fila[:clave])

      Helic3::Catalogo::Parametro.create!(fila.merge(account: @account))
    end
  end

  # COR-01: una plantilla por proceso (busca el proceso por codigo; si no
  # existe en la cuenta, se omite y se reporta por log, igual que
  # tabla_lista? -- no revienta la migracion) + la de cierre de caso.
  # COR-08: solo cuando la cuenta no tiene ninguna plantilla. Desde COR-07 un
  # correo se puede eliminar o cambiar de disparador en el panel; como
  # sembrar! corre en cada migracion de siembra, sin esta guarda el correo
  # eliminado reapareceria activo y volveria a enviarse al cliente.
  def sembrar_plantillas_correo
    return unless tabla_lista?(Helic3::PlantillaCorreo)
    return if Helic3::PlantillaCorreo.exists?(account: @account)

    PLANTILLAS_CORREO.each { |fila| sembrar_plantilla_de_proceso(fila) }
    sembrar_plantilla_cierre_caso
  end

  def sembrar_plantilla_de_proceso(fila)
    proceso = Helic3::Catalogo::ProcesoGarantia.find_by(account: @account, codigo: fila[:proceso])
    if proceso.nil?
      Rails.logger.warn("[Helic3][semilla] proceso #{fila[:proceso]} no existe en la cuenta #{@account.id}; " \
                        'se omite su plantilla de correo')
      return
    end
    return if Helic3::PlantillaCorreo.exists?(account: @account, proceso_garantia: proceso)

    Helic3::PlantillaCorreo.create!(account: @account, proceso_garantia: proceso, disparador: 'proceso_garantia',
                                    asunto: fila[:asunto], cuerpo: fila[:cuerpo])
  end

  def sembrar_plantilla_cierre_caso
    return if Helic3::PlantillaCorreo.exists?(account: @account, disparador: 'cierre_caso')

    Helic3::PlantillaCorreo.create!(account: @account, disparador: 'cierre_caso',
                                    asunto: PLANTILLA_CIERRE_CASO[:asunto], cuerpo: PLANTILLA_CIERRE_CASO[:cuerpo])
  end

  # SIE-01: si la tabla de un catalogo todavia no existe (p. ej. un ambiente
  # atrasado que corre la siembra por migracion ANTES de la migracion que crea
  # esa tabla), se omite ese catalogo con una linea de log y se sigue con el
  # resto, en vez de reventar la migracion y tumbar el arranque (start.sh corre
  # con set -e). En operacion normal las tablas existen y esto es un no-op.
  def sembrar_alias_centros
    return unless tabla_lista?(Helic3::CentroOperacionAlias)

    ALIAS_CENTROS.each do |nombre_alterno, nombre|
      next if Helic3::CentroOperacionAlias.exists?(account: @account, nombre_alterno: nombre_alterno)

      Helic3::CentroOperacionAlias.create!(account: @account, nombre_alterno: nombre_alterno, nombre: nombre)
    end
  end

  def tabla_lista?(modelo)
    return true if modelo.table_exists?

    Rails.logger.warn("[Helic3][semilla] la tabla #{modelo.table_name} aun no existe; se omite ese catalogo")
    false
  end

  # la semilla solo CREA: si la fila ya existe, no la toca (criterio 7 de
  # CAT-02 — las ediciones por consola no se pisan al re-ejecutar)
  def sembrar_fila(modelo, codigo, atributos)
    return if modelo.exists?(account: @account, codigo: codigo)

    modelo.create!(atributos.merge(account: @account, codigo: codigo))
  end

  def codigo_de(nombre)
    nombre.parameterize(separator: '_')
  end

  def resumen
    {
      categorias: Helic3::Catalogo::Categoria.where(account: @account).count,
      tipos: Helic3::Catalogo::Tipo.where(account: @account).count,
      etapas_pqr: Helic3::Catalogo::EtapaPqr.where(account: @account).count,
      motivos_pqr: Helic3::Catalogo::MotivoPqr.where(account: @account).count,
      resultados: Helic3::Catalogo::Resultado.where(account: @account).count,
      motivos_garantia: Helic3::Catalogo::MotivoGarantia.where(account: @account).count,
      detalles_tipificados: Helic3::Catalogo::DetalleTipificado.where(account: @account).count,
      procesos_garantia: Helic3::Catalogo::ProcesoGarantia.where(account: @account).count,
      coberturas_ciudad: Helic3::Catalogo::CoberturaCiudad.where(account: @account).count,
      parametros: Helic3::Catalogo::Parametro.where(account: @account).count,
      # formatos y plantillas_correo son las tablas mas nuevas: si SIE-01 corre
      # el seeder en una migracion anterior a la de cualquiera de las dos,
      # contar daria PG::UndefinedTable y tumbaria el arranque (start.sh con
      # set -e). conteo_si_existe devuelve 0 mientras la tabla no exista.
      formatos: conteo_si_existe(Helic3::Catalogo::Formato),
      plantillas_correo: conteo_si_existe(Helic3::PlantillaCorreo)
    }
  end

  def conteo_si_existe(modelo)
    return 0 unless modelo.table_exists?

    modelo.where(account: @account).count
  end
end
# rubocop:enable Metrics/ClassLength
