# Instancia B ("Beto"): comprueba que ve el movimiento y el bloqueo de A, que no puede
# saltárselo (desbloqueo a mano y Ctrl+Z) y que, cuando A suelta, puede mover él.
require_relative 'e2e_common'

E = CadLiveE2E
E.role = 'b'
E.safe do
  E.build_model
  E.connect(ENV.fetch('CADLIVE_E2E_URL'), 'Beto')
  E.run([
    ['B conectado', -> { E.connected? }, -> { E.mark('b_connected') }],
    ['A movió', -> { E.marked?('a_moved') }, -> {}],
    ['B ve a A', E.pause(1.5), lambda {
      e = E.entity(0)
      E.check 'B ve el cubo 0 en la posición de A', E.origin(0) == [0.0, 50.0, 0.0]
      E.check 'el cubo 0 está bloqueado en B', e.locked?
      E.check 'el overlay tiene el bloqueo de Ana', E.sync.foreign_locks.any? { |x, u| x == e && u[:name] == 'Ana' }
      # Desbloqueo a mano y movimiento: debe volver solo.
      E.model.start_operation('Desbloquear y mover', true)
      e.locked = false
      e.transform!(Geom::Transformation.translation([100, 0, 0]))
      E.model.commit_operation
    }],
    ['B intentó mover', E.pause(1.5), lambda {
      E.check 'el cambio de B sobre algo de A se revierte', E.origin(0) == [0.0, 50.0, 0.0]
      E.check 'el cubo 0 vuelve a quedar bloqueado', E.entity(0).locked?
      Sketchup.send_action('editUndo:')
    }],
    ['B pulsó Ctrl+Z', E.pause(1.5), lambda {
      E.check 'Ctrl+Z en B no deshace el movimiento de A', E.origin(0) == [0.0, 50.0, 0.0]
      E.mark('b_checked')
    }],
    ['A soltó', -> { E.marked?('a_released') }, -> {}],
    ['B ve el desbloqueo', E.pause(1.5), lambda {
      E.check 'el cubo 0 queda libre en B', !E.entity(0).locked?
      E.model.selection.add(E.entity(0))
    }],
    ['B tiene el bloqueo', E.pause(1.5), lambda {
      E.check 'B obtuvo el bloqueo', E.sync.instance_variable_get(:@owners)[E::GUIDS[0]] == E.connected?
      E.user_move(0, [0, 0, 20])
    }],
    ['B movió', E.pause(1.5), lambda {
      E.check 'el movimiento propio de B se queda', E.origin(0) == [0.0, 50.0, 20.0]
      E.mark('b_moved')
    }]
  ])
end
