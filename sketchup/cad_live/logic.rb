# Reglas puras del plugin, sin API de SketchUp, para poder probarlas fuera.
require 'set'

module CadLive
  module Logic
    TOLERANCE = 1e-9

    def self.same_transform?(a, b, tol = TOLERANCE)
      return false if a.nil? || b.nil? || a.size != b.size
      a.each_with_index.all? { |v, i| (v - b[i]).abs <= tol }
    end

    # Qué hacer con un objeto después de un cambio local o un deshacer:
    # lo que no es tuyo vuelve al servidor; lo tuyo o libre se envía.
    def self.reconcile(local:, server:, owner:, me:)
      foreign = owner && owner != me
      if server.nil?
        foreign ? :none : :send
      elsif same_transform?(local, server)
        :none
      else
        foreign ? :revert : :send
      end
    end

    # Dueño efectivo para reconcile. Al deshacer, un cambio remoto deshecho
    # no debe reenviarse como propio: el último autor cuenta como dueño.
    def self.owner_for(lock_owner:, last_writer:, undo:)
      lock_owner || (undo ? last_writer : nil)
    end

    def self.owned_guids(locks, me)
      Set.new(locks.select { |l| l['owner'] == me }.map { |l| l['guid'] })
    end

    def self.selection_diff(prev, cur)
      [cur - prev, prev - cur]
    end
  end
end
