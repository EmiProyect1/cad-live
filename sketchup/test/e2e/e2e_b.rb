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
    }],
    ['B guarda con un bloqueo ajeno', E.pause(0.5), lambda {
      # SketchUp no deja cargar un modelo en sí mismo: se mira el estado en el momento de guardar.
      # Este observer se registra después del de cad-live, así que ve lo que se escribe.
      probe = Class.new(Sketchup::ModelObserver) do
        attr_reader :locked_at_save
        def onPreSaveModel(_m) = (@locked_at_save = CadLiveE2E.entity(0).locked?)
      end.new
      E.model.add_observer(probe)
      E.model.save(File.join(E::OUT, 'b_saved.skp'))
      E.model.remove_observer(probe)
      E.check 'el .skp se guarda sin el bloqueo de otra persona', probe.locked_at_save == false
      E.check 'tras guardar, el cubo 0 sigue bloqueado en B', E.entity(0).locked?
      E.mark('b_checked')
    }],
    ['A soltó', -> { E.marked?('a_released') }, -> {}],
    ['B ve el desbloqueo', E.pause(1.5), lambda {
      E.check 'el cubo 0 queda libre en B', !E.entity(0).locked?
      Sketchup.send_action('editUndo:')
    }],
    ['B deshace tras el desbloqueo', E.pause(1.5), lambda {
      E.check 'Ctrl+Z no vuelve a bloquear un objeto libre', !E.entity(0).locked?
      E.model.selection.add(E.entity(0))
    }],
    ['B tiene el bloqueo', E.pause(1.5), lambda {
      E.check 'B obtuvo el bloqueo', E.sync.instance_variable_get(:@owners)[E::GUIDS[0]] == E.connected?
      E.user_move(0, [0, 0, 20])
    }],
    ['B movió', E.pause(1.5), lambda {
      E.check 'el movimiento propio de B se queda', E.origin(0) == [0.0, 50.0, 20.0]
      E.mark('b_moved')
    }],
    ['A bloqueó el cubo 1', -> { E.marked?('a_locked1') }, -> {}],
    ['B ve el cubo 1 bloqueado', E.pause(1.5), lambda {
      E.check 'el cubo 1 está bloqueado en B', E.entity(1).locked?
      E.check 'B ve el cubo 2 movido por A', E.origin(2) == [60.0, 0.0, 30.0]
      Sketchup.send_action('editUndo:')
    }],
    ['B deshace con cambios ajenos de por medio', E.pause(1.5), lambda {
      E.check 'Ctrl+Z deshace el último movimiento propio aunque lleguen cambios de otros', E.origin(0) == [0.0, 50.0, 0.0]
      E.check 'Ctrl+Z no deshace el movimiento de A en el cubo 2', E.origin(2) == [60.0, 0.0, 30.0]
      E.check 'tras Ctrl+Z el cubo 1 sigue bloqueado', E.entity(1).locked?
      Sketchup.send_action('editRedo:')
    }],
    ['B rehace', E.pause(1.5), lambda {
      # Limitación conocida: devolver los cambios ajenos tras Ctrl+Z vacía la lista de rehacer.
      E.check 'tras Ctrl+Y el cubo 2 sigue donde lo dejó A', E.origin(2) == [60.0, 0.0, 30.0]
      E.mark('b_saw1')
    }],
    ['A entró al cubo 2', -> { E.marked?('a_entered2') }, -> {}],
    ['B ve el cubo 2 bloqueado', E.pause(1.5), lambda {
      E.check 'editar un grupo por dentro lo mantiene bloqueado', E.entity(2).locked?
      CadLive.instance_variable_get(:@dialog).close
    }],
    ['B cerró el panel', E.pause(1.5), lambda {
      E.check 'al cerrar el panel se quitan los bloqueos ajenos', !E.entity(1).locked? && !E.entity(2).locked?
      E.check 'al cerrar el panel el overlay queda vacío', E.sync.foreign_locks.empty?
    }]
  ])
end
