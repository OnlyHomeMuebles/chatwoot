# Bandeja de PQR (BAN-01): indice de solo lectura de los expedientes de la cuenta,
# con filtros y paginacion resueltos en SQL. Endpoint propio (no tickets#index)
# porque los dos consumidores piden cosas distintas: el panel de conversacion
# quiere los uno o dos expedientes de ESA conversacion con su reloj derivado; la
# bandeja quiere UNA pagina de la cuenta con filtros y conteos. Mezclarlos
# obligaria a cambiar la forma de la respuesta que el panel ya consume.
#
# El semaforo NO se filtra en SQL (es derivado: dias habiles + festivos). La fila
# expone dias_habiles_restantes (calculo en memoria, sin consulta) y la respuesta
# lleva los umbrales del catalogo una sola vez; el cliente pinta el color con esos
# dos datos, sin duplicar la regla de dias habiles (que vive en el backend).
class Api::V1::Accounts::Helic3::PqrController < Api::V1::Accounts::BaseController
  RESULTS_PER_PAGE = 25

  before_action :check_authorization

  def index
    filtrados = aplicar_filtros(expedientes_de_la_cuenta)
    @pqr = ordenar(filtrados).page(pagina_actual).per(RESULTS_PER_PAGE)
    @total = @pqr.total_count
    @umbrales = umbrales_pqr
    # Decision (VIS-02, resuelta en revision): las metricas SI respetan el mismo
    # filtro que la pagina, no el total de la cuenta. BAN-01 asumia lo contrario
    # (metricas fijas, el filtro solo sobre la tabla); con el tabbar a la vista el
    # usuario entiende que ve un subconjunto, y es la lectura correcta del
    # criterio 1. Van en una consulta aparte de la pagina y sobre un scope limpio
    # (sin includes) para que los conteos no se inflen.
    @metricas = metricas_pqr(aplicar_filtros(Current.account.tickets))
  end

  # Cola de decisiones (DEC-01): lo que el agente propuso y espera a una persona.
  # Ordena por urgencia del reloj legal (las vencidas arriba). Es lo que la hace
  # util. La regla de que exige aprobacion no se escribe aqui: viene de la marca
  # del catalogo (el agente solo guarda la propuesta cuando el resultado la exige).
  def decisiones
    @decisiones = Current.account.tickets
                         .con_decision_pendiente
                         .includes(:categoria, :etapa, conversation: :contact)
                         .order(Arel.sql('plazo_respuesta_vence_at ASC NULLS LAST'))
    @propuestas = propuestas_por_id(@decisiones)
  end

  # Exportar (BAN-04): todos los expedientes de la vista (mismos filtros y orden
  # que index, sin paginar) en CSV, una fila por producto.
  def exportar
    expedientes = ordenar(aplicar_filtros(Current.account.tickets))
    send_data Helic3::Exportaciones::BandejaPqr.new(expedientes).csv,
              filename: "pqr-garantias-#{Helic3::CalendarioHabil.hoy.iso8601}.csv", type: 'text/csv'
  end

  # Contadores del rail (VIS-05): solo dos numeros con COUNT. NO trae registros ni
  # escribe el estado de la bandeja, y corre en cada carga del dashboard, asi que
  # debe ser barato. Fuente propia justamente para no pisar records/meta de index.
  def contadores
    scope = Current.account.tickets
    render json: {
      sin_responder: scope.where(respondida_at: nil).count,
      decisiones_pendientes: scope.con_decision_pendiente.count
    }
  end

  private

  # Metricas del encabezado (VIS-02): conteos en SQL sobre el scope ya
  # filtrado. Ninguno calcula dias habiles (eso es derivado y caro): "dentro de
  # plazo" y "vencen esta semana" usan la fecha de vencimiento tal cual la columna.
  def metricas_pqr(scope)
    ahora = Time.current
    # BAN-04: por radicada_at, nunca created_at (la migracion deja created_at en
    # el dia de la carga). Como Indicadores: fuera las categorias sin radicado y
    # los registros que nunca pasaron por Radicar.
    radicadas = scope.cuenta_para_sic.where.not(radicada_at: nil)
    {
      radicadas: radicadas.count,
      radicadas_mes: radicadas.where(radicada_at: Time.find_zone!(Helic3::CalendarioHabil::ZONA).now.beginning_of_month..).count,
      # dentro de plazo: respondidas, o con el plazo aun por vencer
      dentro_plazo: scope.where('respondida_at IS NOT NULL OR plazo_respuesta_vence_at >= ?', ahora).count,
      sin_responder: scope.where(respondida_at: nil).count,
      # abren garantia: las que tienen un radicado de garantia colgando
      abren_garantia: scope.joins(:garantia).count,
      # vencen esta semana: sin responder y con el plazo entre hoy y +7 dias
      vencen_semana: scope.where(respondida_at: nil)
                          .where(plazo_respuesta_vence_at: ahora..(ahora + 7.days)).count
    }
  end

  # Precarga los resultados propuestos (uno por expediente, guardado en
  # pqrs_metadata) en una sola consulta, para que la fila no dispare un N+1.
  def propuestas_por_id(decisiones)
    ids = decisiones.filter_map { |t| t.pqrs_metadata['resultado_propuesto_id'] }.uniq
    Helic3::Catalogo::Resultado.where(account: Current.account, id: ids).index_by(&:id)
  end

  # Solo lectura (index y decisiones): se autoriza con index? explicito para no
  # depender del nombre de la accion (Pundit buscaria decisiones?, que no existe).
  # ensure_current_account (base) ya acota a la cuenta; no se reimplementa.
  def check_authorization
    authorize(Helic3::Ticket, :index?)
  end

  # includes de la clasificacion, garantia, datos y el responsable para que la fila
  # no dispare una consulta por expediente. conversation:contact alimenta "cliente";
  # datos alimenta documento y ciudad (VIS-02); garantia alimenta su columna.
  def expedientes_de_la_cuenta
    Current.account.tickets.includes(:categoria, :tipo, :motivo_pqr, :etapa, :datos,
                                     { garantia: { items: :proceso } },
                                     { assignee: { avatar_attachment: :blob } },
                                     { conversation: :contact })
  end

  # Filtros por columna directa: cada uno se aplica solo si viene el parametro.
  FILTROS_DIRECTOS = %i[categoria_id tipo_id etapa_id assignee_id].freeze

  def aplicar_filtros(scope)
    scope = FILTROS_DIRECTOS.reduce(scope) do |acc, columna|
      params[columna].present? ? acc.where(columna => params[columna]) : acc
    end
    scope = filtrar_por_texto(scope)
    scope = solo_sin_responder(scope)
    scope = solo_vencidas(scope)
    scope = filtrar_por_estado_garantia(scope)
    scope = filtrar_por_proceso_garantia(scope)
    filtrar_por_origen(scope)
  end

  # BAN-03: estado de la garantia, independiente de la etapa de la PQR (una PQR
  # solucionada puede tener su garantia aun en proceso). El estado sale de
  # cerrada_at, como en el expediente y en Indicadores. Subconsulta por ticket_id:
  # no agrega JOIN, asi que no infla los conteos de las metricas.
  # sin_garantia: las PQR que no abrieron garantia (ticket_id es NOT NULL, asi
  # que el NOT IN no tropieza con nulos).
  ESTADOS_GARANTIA = %w[en_proceso finalizada sin_garantia].freeze

  def filtrar_por_estado_garantia(scope)
    estado = params[:garantia_estado].to_s
    return scope unless ESTADOS_GARANTIA.include?(estado)

    garantias = Helic3::Garantia.where(account_id: Current.account.id)
    return scope.where.not(id: garantias.select(:ticket_id)) if estado == 'sin_garantia'

    garantias = estado == 'en_proceso' ? garantias.where(cerrada_at: nil) : garantias.where.not(cerrada_at: nil)
    scope.where(id: garantias.select(:ticket_id))
  end

  # BAN-03: el proceso que muestra la columna (proceso_actual, en SQL).
  def filtrar_por_proceso_garantia(scope)
    return scope if params[:garantia_proceso_id].blank?

    garantias = Helic3::Garantia.where(account_id: Current.account.id)
                                .where("#{Helic3::Garantia.sql_proceso_actual} = ?", params[:garantia_proceso_id].to_i)
    scope.where(id: garantias.select(:ticket_id))
  end

  # BAN-03: orden por columna desde el encabezado. Lista blanca de expresiones (el
  # parametro nunca se interpola). Cada una es una subconsulta escalar sobre la
  # fila, no un JOIN: no choca con el includes ni con el LEFT JOIN del buscador.
  # Los vacios (sin motivo, sin garantia, sin asignar) siempre van al final, en
  # ambas direcciones. Sin orden pedido (BAN-06), por radicado de mayor a menor:
  # created_at no sirve porque la migracion lo dejo en el dia de la carga.
  GARANTIA_DEL_TICKET = 'FROM helic3_garantias h3_g WHERE h3_g.ticket_id = helic3_tickets.id LIMIT 1'.freeze

  def orden_garantia_sql
    procesos = 'helic3_catalogo_procesos_garantia'
    [
      # primero las que siguen en proceso, luego las finalizadas
      "(SELECT CASE WHEN h3_g.cerrada_at IS NULL THEN 0 ELSE 1 END #{GARANTIA_DEL_TICKET})",
      # dentro de cada estado, por avance del proceso en el catalogo
      "(SELECT (SELECT h3_p.posicion FROM #{procesos} h3_p " \
      "WHERE h3_p.id = #{Helic3::Garantia.sql_proceso_actual('h3_g')}) #{GARANTIA_DEL_TICKET})",
      "(SELECT h3_g.display_id #{GARANTIA_DEL_TICKET})"
    ]
  end

  def ordenes_por_columna
    {
      'cliente' => ['LOWER(COALESCE((SELECT contacts.name FROM conversations ' \
                    'INNER JOIN contacts ON contacts.id = conversations.contact_id ' \
                    'WHERE conversations.id = helic3_tickets.conversation_id), helic3_tickets.title))'],
      'radicado' => ['helic3_tickets.display_id'],
      'motivo' => ['(SELECT LOWER(h3_m.nombre) FROM helic3_catalogo_motivos_pqr h3_m ' \
                   'WHERE h3_m.id = helic3_tickets.motivo_pqr_id)'],
      'etapa' => ['(SELECT h3_e.posicion FROM helic3_catalogo_etapas_pqr h3_e WHERE h3_e.id = helic3_tickets.etapa_id)'],
      'garantia' => orden_garantia_sql,
      'vencimiento' => ['helic3_tickets.plazo_respuesta_vence_at'],
      'responsable' => ['(SELECT LOWER(users.name) FROM users WHERE users.id = helic3_tickets.assignee_id)']
    }
  end

  def ordenar(scope)
    expresiones = ordenes_por_columna[params[:sort].to_s]
    return scope.order(display_id: :desc) unless expresiones

    direccion = params[:direction].to_s.casecmp('desc').zero? ? 'DESC' : 'ASC'
    clausulas = expresiones.map { |sql| "#{sql} #{direccion} NULLS LAST" }
    scope.order(Arel.sql(clausulas.join(', ')), created_at: :desc, id: :desc)
  end

  # Tab "Sin responder" (VIS-02): sin sello de respuesta. Columna directa, en SQL.
  def solo_sin_responder(scope)
    return scope unless ActiveModel::Type::Boolean.new.cast(params[:sin_responder])

    scope.where(respondida_at: nil)
  end

  # q busca por nombre del cliente, titulo o numero de radicado (el display_id).
  # references(:contacts) para que el LEFT JOIN conviva con el includes de arriba.
  def filtrar_por_texto(scope)
    return scope if params[:q].blank?

    termino = "%#{params[:q].to_s.strip}%"
    scope.left_joins(conversation: :contact)
         .references(:contacts)
         .where('contacts.name ILIKE :q OR helic3_tickets.title ILIKE :q OR ' \
                'CAST(helic3_tickets.display_id AS TEXT) ILIKE :q', q: termino)
  end

  # Vencidas: con plazo pasado y sin responder. Ambas son columnas, se resuelve en SQL.
  def solo_vencidas(scope)
    return scope unless ActiveModel::Type::Boolean.new.cast(params[:vencidas])

    scope.where(respondida_at: nil).where('plazo_respuesta_vence_at < ?', Time.current)
  end

  # Bandeja del Agente IA (BAN-02): solo los expedientes que el agente radico
  # por su cuenta. Mismo patron de filtro opcional que los de arriba.
  def filtrar_por_origen(scope)
    return scope unless params[:origen] == 'agente'

    scope.origen_agente
  end

  # Umbrales del semaforo PQR, leidos una sola vez por peticion. Si la cuenta aun
  # no los tiene sembrados, la bandeja no debe caerse: el cliente simplemente no
  # pinta color hasta que se configuren (nil).
  def umbrales_pqr
    Helic3::ParametrosGarantia.desde_catalogo(Current.account, ambito: :pqr)
  rescue Helic3::ParametrosGarantia::ParametroFaltante
    nil
  end

  def pagina_actual
    params[:page].presence || 1
  end
end
