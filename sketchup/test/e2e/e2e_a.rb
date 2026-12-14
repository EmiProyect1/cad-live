# Instancia A ("Ana"): selecciona y mueve el cubo 0, luego lo suelta y comprueba el movimiento de B.
require_relative 'e2e_common'

E = CadLiveE2E
E.role = 'a'
E.safe do
  E.build_model
  E.connect(ENV.fetch('CADLIVE_E2E_URL'), 'Ana')
  E.run([
    ['A conectada', -> { E.connected? }, -> { E.mark('a_connected') }],
    ['B conectado', -> { E.marked?('b_connected') }, -> { E.model.selection.add(E.entity(0)) }],
    ['A tiene el bloqueo', E.pause(1.5), lambda {
      E.check 'A obtuvo el bloqueo del cubo 0', E.sync.instance_variable_get(:@owners)[E::GUIDS[0]] == E.connected?
      E.user_move(0, [0, 50, 0])
    }],
    ['A movió', E.pause(1.5), -> { E.log("origen A cubo 0: #{E.origin(0)}"); E.mark('a_moved') }],
    ['B revisó', -> { E.marked?('b_checked') }, lambda {
      E.check 'el cubo 0 de A sigue donde A lo dejó', E.origin(0) == [0.0, 50.0, 0.0]
      E.model.selection.clear
      E.mark('a_released')
    }],
    ['B movió', -> { E.marked?('b_moved') }, -> {}],
    ['A ve el movimiento de B', E.pause(1.5), lambda {
      E.check 'A ve el cubo 0 movido por B', E.origin(0) == [0.0, 50.0, 20.0]
      E.model.selection.clear
      E.user_move(2, [0, 0, 30]) # cambio remoto que llega a B después de su propio movimiento
      E.model.selection.add(E.entity(1))
    }],
    ['A bloqueó el cubo 1', E.pause(1.5), -> { E.mark('a_locked1') }],
    ['B vio el cubo 1', -> { E.marked?('b_saw1') }, lambda {
      # Doble clic para editar el grupo: la selección queda vacía pero se sigue trabajando en el cubo 2.
      E.model.selection.clear
      E.model.active_path = [E.entity(2)]
    }],
    ['A entró al cubo 2', E.pause(1.5), -> { E.mark('a_entered2') }],
    ['B cerró el panel', -> { E.marked?('b_fin') }, -> {}]
  ])
end
