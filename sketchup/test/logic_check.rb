# Verificación de CadLive::Logic. Se ejecuta con `ruby sketchup/test/logic_check.rb`
# o desde la Consola Ruby de SketchUp con `load 'RUTA/sketchup/test/logic_check.rb'`.
require 'set'
require_relative '../cad_live/logic'

module CadLive
  module LogicCheck
    def self.check(cond, msg)
      raise "FALLA: #{msg}" unless cond
    end

    def self.run
      l = CadLive::Logic
      t1 = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1].map(&:to_f)
      t2 = t1.dup.tap { |t| t[12] = 10.0 }

      check l.reconcile(local: t1, server: t1, owner: nil, me: 'yo') == :none, 'igual al servidor → :none'
      check l.reconcile(local: t2, server: t1, owner: 'otro', me: 'yo') == :revert, 'de otro y distinto → :revert'
      check l.reconcile(local: t2, server: t1, owner: nil, me: 'yo') == :send, 'libre y distinto → :send'
      check l.reconcile(local: t2, server: t1, owner: 'yo', me: 'yo') == :send, 'mío y distinto → :send'
      check l.reconcile(local: t2, server: nil, owner: nil, me: 'yo') == :send, 'sin servidor y libre → :send'
      check l.reconcile(local: t2, server: nil, owner: 'yo', me: 'yo') == :send, 'sin servidor y mío → :send'
      check l.reconcile(local: t2, server: nil, owner: 'otro', me: 'yo') == :none, 'sin servidor y de otro → :none'

      check l.same_transform?(t1, t1.map { |v| v + 1e-12 }), 'tolera 1e-12'
      check !l.same_transform?(t1, t1.dup.tap { |t| t[0] += 1e-6 }), 'distingue 1e-6'

      # Tras deshacer, un objeto libre cuyo último cambio fue de otra persona cuenta como suyo.
      check l.owner_for(lock_owner: 'a', last_writer: 'b', undo: true) == 'a', 'owner_for: manda el bloqueo'
      check l.owner_for(lock_owner: nil, last_writer: 'b', undo: true) == 'b', 'owner_for: deshacer usa último autor'
      check l.owner_for(lock_owner: nil, last_writer: 'b', undo: false).nil?, 'owner_for: sin deshacer, libre'

      # Al reconectar, lo que el servidor dice que es mío cuenta como "seleccionado" para poder soltarlo.
      locks = [{ 'guid' => 'g1', 'owner' => 'yo' }, { 'guid' => 'g2', 'owner' => 'otro' }]
      check l.owned_guids(locks, 'yo') == Set['g1'], 'owned_guids'

      check l.selection_diff(Set['a', 'b'], Set['b', 'c']) == [Set['c'], Set['a']], 'selection_diff'
      puts 'OK'
    end
  end
end

CadLive::LogicCheck.run
